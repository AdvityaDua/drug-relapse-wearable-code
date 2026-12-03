"""Patient-specific EMA questionnaires and retry-safe submissions."""
import math
from uuid import UUID
from django.db import IntegrityError, transaction
from django.db.models import Q
from django.core.exceptions import ValidationError
from .ema_schema import validate_questionnaire
from django.utils.dateparse import parse_datetime
from django.utils import timezone
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from .models import EMAQuestionnaire, EMASubmission
from .study import patient_for


def validate_answers(questions, answers):
    try:
        validate_questionnaire(questions)
    except ValidationError:
        return 'Questionnaire definition is invalid.'
    if not isinstance(answers, dict) or not answers: return 'Provide at least one answer.'
    ids = set()
    for q in questions:
        if not isinstance(q, dict): return 'Questionnaire definition is invalid.'
        key, label, kind = q.get('id'), q.get('label'), q.get('type')
        if not isinstance(key, str) or not key or key in ids or not isinstance(label, str) or not label.strip() or kind not in ('text', 'integer', 'decimal', 'boolean', 'single_choice', 'multiple_choice'):
            return 'Questionnaire definition is invalid.'
        ids.add(key)
        value = answers.get(key)
        if value is None or (isinstance(value, str) and not value.strip()) or value == []:
            if q.get('required', False): return f'An answer is required for {key}.'
            continue
        if kind == 'text' and (not isinstance(value, str) or len(value) > 4000): return f'Invalid answer for {key}.'
        if kind == 'boolean' and not isinstance(value, bool): return f'Invalid answer for {key}.'
        if kind in ('integer', 'decimal'):
            if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) or (kind == 'integer' and not isinstance(value, int)):
                return f'Invalid answer for {key}.'
            if ('min' in q and value < q['min']) or ('max' in q and value > q['max']): return f'Answer out of range for {key}.'
        if kind in ('single_choice', 'multiple_choice'):
            options = q.get('options')
            if not isinstance(options, list) or not options or not all(isinstance(o, dict) and isinstance(o.get('value'), str) and isinstance(o.get('label'), str) for o in options): return 'Questionnaire options are invalid.'
            allowed = {o['value'] for o in options}
            values = [value] if kind == 'single_choice' else value
            if not isinstance(values, list) or not all(isinstance(v, str) and v in allowed for v in values) or len(values) != len(set(values)): return f'Invalid answer for {key}.'
    if set(answers) - ids: return 'Unknown question in answers.'
    return None


class EMAQuestionnaireListView(APIView):
    permission_classes = [IsAuthenticated]
    def get(self, request, patient_id):
        patient = patient_for(request, patient_id)
        questionnaires = EMAQuestionnaire.objects.filter(Q(available_to_all=True) | Q(patients=patient), is_active=True).distinct().order_by('title', 'version', 'id')
        return Response([{'id': q.id, 'title': q.title, 'version': q.version, 'questions': q.questions} for q in questionnaires])


class EMASubmissionView(APIView):
    permission_classes = [IsAuthenticated]
    def post(self, request, patient_id):
        patient = patient_for(request, patient_id)
        try:
            submission_id = UUID(str(request.data.get('submission_id', '')))
        except (ValueError, TypeError, AttributeError):
            return Response({'detail': 'A valid submission ID is required.'}, status=400)
        questionnaire_id = request.data.get('questionnaire_id')
        if not isinstance(questionnaire_id, int) or isinstance(questionnaire_id, bool) or questionnaire_id < 1:
            return Response({'detail': 'A valid questionnaire ID is required.'}, status=400)
        answers = request.data.get('answers')
        timestamp = request.data.get('completed_at')
        completed_at = parse_datetime(timestamp) if isinstance(timestamp, str) else None
        if completed_at is None or timezone.is_naive(completed_at):
            return Response({'detail': 'A timestamp with timezone is required.'}, status=400)
        existing = EMASubmission.objects.filter(submission_id=submission_id).first()
        if existing:
            if existing.patient_id != patient.id or existing.questionnaire_id != questionnaire_id or existing.answers != answers or existing.completed_at != completed_at:
                return Response({'detail': 'Submission ID already used for different data.'}, status=409)
            return Response({'id': existing.pk, 'submission_id': str(submission_id), 'received_at': existing.received_at, 'replayed': True})
        questionnaire = EMAQuestionnaire.objects.filter(Q(available_to_all=True) | Q(patients=patient), pk=questionnaire_id, is_active=True).distinct().first()
        if not questionnaire:
            return Response({'detail': 'Questionnaire not available for this patient.'}, status=404)
        error = validate_answers(questionnaire.questions, answers)
        if error: return Response({'detail': error}, status=400)
        try:
            with transaction.atomic():
                record = EMASubmission.objects.create(submission_id=submission_id, patient=patient, questionnaire=questionnaire,
                    questionnaire_snapshot={'title': questionnaire.title, 'version': questionnaire.version, 'questions': questionnaire.questions},
                    answers=answers, completed_at=completed_at, recorded_by=request.user)
        except IntegrityError:
            record = EMASubmission.objects.get(submission_id=submission_id)
            if record.patient_id != patient.id or record.questionnaire_id != questionnaire_id or record.answers != answers or record.completed_at != completed_at:
                return Response({'detail': 'Submission ID already used for different data.'}, status=409)
            return Response({'id': record.pk, 'submission_id': str(submission_id), 'received_at': record.received_at, 'replayed': True})
        return Response({'id': record.pk, 'submission_id': str(submission_id), 'received_at': record.received_at, 'replayed': False}, status=201)
