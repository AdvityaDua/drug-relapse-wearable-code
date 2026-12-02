"""Configurable EMA forms and admission-relative administrations."""
from datetime import timedelta
from django.db import IntegrityError, transaction
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import serializers, status
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from .models import EMAForm, EMAResponse
from .views import get_patient


class QuestionSerializer(serializers.Serializer):
    id = serializers.RegexField(r'^[a-zA-Z0-9_-]{1,40}$')
    label = serializers.CharField(max_length=500)
    type = serializers.ChoiceField(choices=['short', 'range', 'single', 'multiple'])
    required = serializers.BooleanField(default=True)
    options = serializers.ListField(child=serializers.CharField(max_length=200, allow_blank=False), required=False, max_length=30)
    min = serializers.IntegerField(required=False, min_value=-1000, max_value=1000)
    max = serializers.IntegerField(required=False, min_value=-1000, max_value=1000)

    def validate(self, attrs):
        kind = attrs['type']
        if kind in ('single', 'multiple'):
            options = attrs.get('options', [])
            if len(options) < 2 or len(options) != len(set(options)):
                raise serializers.ValidationError('Choice questions need at least two distinct options.')
        if kind == 'range' and ('min' not in attrs or 'max' not in attrs or attrs['min'] >= attrs['max']):
            raise serializers.ValidationError('Range needs a minimum less than its maximum.')
        return attrs


class FormSerializer(serializers.ModelSerializer):
    questions = QuestionSerializer(many=True, allow_empty=False, max_length=50)
    study_days = serializers.ListField(child=serializers.IntegerField(min_value=1, max_value=3650), min_length=1, max_length=100)
    class Meta:
        model = EMAForm
        fields = ['id', 'title', 'instructions', 'questions', 'study_days', 'active', 'created_by', 'created_at']
        read_only_fields = ['id', 'active', 'created_by', 'created_at']
    def validate_questions(self, value):
        ids = [q['id'] for q in value]
        if len(ids) != len(set(ids)):
            raise serializers.ValidationError('Question IDs must be unique.')
        return value
    def validate_study_days(self, value):
        if len(value) != len(set(value)):
            raise serializers.ValidationError('Study days must be unique.')
        return sorted(value)


class Forms(APIView):
    permission_classes = [IsAuthenticated]
    def get(self, request):
        return Response(FormSerializer(EMAForm.objects.filter(active=True).order_by('-created_at'), many=True).data)
    def post(self, request):
        if request.user.role != 'doctor':
            return Response({'detail': 'Only doctors may create forms.'}, status=403)
        serializer = FormSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        serializer.save(created_by=request.user)
        return Response(serializer.data, status=201)


class PatientEMAs(APIView):
    permission_classes = [IsAuthenticated]
    def get(self, request, patient_id):
        patient = get_patient(patient_id)
        if not patient:
            return Response({'detail': 'Patient not found.'}, status=404)
        responses = EMAResponse.objects.filter(patient=patient).select_related('recorded_by')
        by_key = {(r.form_id, r.scheduled_day): r for r in responses}
        result = []
        for form in EMAForm.objects.filter(active=True).order_by('id'):
            for day in form.study_days:
                entry = by_key.get((form.id, day))
                scheduled = patient.admission_date + timedelta(days=day - 1) if patient.admission_date else None
                result.append({'form': FormSerializer(form).data, 'day': day,
                    'scheduled_date': entry.scheduled_date if entry else scheduled,
                    'response': {'id': entry.id, 'answers': entry.answers, 'conducted_at': entry.conducted_at,
                                 'recorded_at': entry.recorded_at, 'recorded_by': entry.recorded_by_id} if entry else None})
        return Response({'admission_date': patient.admission_date, 'items': result})

    def post(self, request, patient_id):
        patient = get_patient(patient_id)
        if not patient:
            return Response({'detail': 'Patient not found.'}, status=404)
        form_id = request.data.get('form_id')
        if isinstance(form_id, bool) or not isinstance(form_id, int) or form_id < 1:
            raise serializers.ValidationError({'form_id': 'Select a questionnaire.'})
        form = get_object_or_404(EMAForm, pk=form_id, active=True)
        day = request.data.get('day')
        if isinstance(day, bool) or not isinstance(day, int) or day not in form.study_days:
            raise serializers.ValidationError({'day': 'Select a scheduled day.'})
        if not patient.admission_date:
            raise serializers.ValidationError({'admission_date': 'Record the admission date first.'})
        answers = request.data.get('answers')
        if not isinstance(answers, dict):
            raise serializers.ValidationError({'answers': 'Expected an object.'})
        questions = {q['id']: q for q in form.questions}
        if set(answers) - set(questions):
            raise serializers.ValidationError({'answers': 'Unknown question.'})
        for key, q in questions.items():
            value = answers.get(key)
            if value is None or value == '' or value == []:
                if q['required']:
                    raise serializers.ValidationError({'answers': f"{q['label']} is required."})
                continue
            kind = q['type']
            valid = (kind == 'short' and isinstance(value, str) and len(value) <= 2000 or
                     kind == 'range' and isinstance(value, int) and not isinstance(value, bool) and q['min'] <= value <= q['max'] or
                     kind == 'single' and isinstance(value, str) and value in q['options'] or
                     kind == 'multiple' and isinstance(value, list) and all(isinstance(v, str) and v in q['options'] for v in value) and len(value) == len(set(value)))
            if not valid:
                raise serializers.ValidationError({'answers': f"Invalid answer for {q['label']}."})
        field = serializers.DateTimeField()
        conducted_at = field.run_validation(request.data.get('conducted_at')) if request.data.get('conducted_at') else timezone.now()
        try:
            with transaction.atomic():
                obj = EMAResponse.objects.create(form=form, patient=patient, scheduled_day=day,
                    scheduled_date=patient.admission_date + timedelta(days=day-1), answers=answers,
                    conducted_at=conducted_at, recorded_by=request.user)
        except IntegrityError:
            return Response({'detail': 'This scheduled EMA has already been recorded.'}, status=409)
        return Response({'id': obj.id}, status=status.HTTP_201_CREATED)
