"""Study data endpoints; no automated clinical interpretation."""
import csv
from django.http import StreamingHttpResponse
from django.db.models import Avg, Count, Q
from rest_framework import serializers, status
from rest_framework.generics import ListCreateAPIView, RetrieveUpdateAPIView
from rest_framework.pagination import PageNumberPagination
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from .models import AssessmentSession, ConsentEvent, SensorReading
from .serializers import SensorReadingSerializer
from .views import get_patient
from rest_framework.exceptions import NotFound


def patient_for(request, patient_id):
    patient = get_patient(patient_id)
    if patient is None:
        raise NotFound('Patient not found.')
    return patient


class SessionSerializer(serializers.ModelSerializer):
    class Meta:
        model = AssessmentSession
        fields = ['id', 'label', 'scheduled_date', 'completed_at', 'context', 'created_by', 'created_at']
        read_only_fields = ['id', 'created_by', 'created_at']

    def validate_context(self, value):
        if not isinstance(value, dict):
            raise serializers.ValidationError('Expected a JSON object.')
        return value


class ConsentSerializer(serializers.ModelSerializer):
    class Meta:
        model = ConsentEvent
        fields = ['id', 'status', 'protocol_version', 'note', 'recorded_by', 'recorded_at']
        read_only_fields = ['id', 'recorded_by', 'recorded_at']


class SessionListView(ListCreateAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = SessionSerializer

    def get_queryset(self):
        return AssessmentSession.objects.filter(patient=patient_for(self.request, self.kwargs['patient_id'])).order_by('-created_at', '-id')

    def perform_create(self, serializer):
        serializer.save(patient=patient_for(self.request, self.kwargs['patient_id']), created_by=self.request.user)


class ConsentListView(ListCreateAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = ConsentSerializer

    def get_queryset(self):
        return ConsentEvent.objects.filter(patient=patient_for(self.request, self.kwargs['patient_id'])).order_by('-recorded_at', '-id')

    def perform_create(self, serializer):
        serializer.save(patient=patient_for(self.request, self.kwargs['patient_id']), recorded_by=self.request.user)


class IngestionSyncView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, patient_id):
        patient = patient_for(request, patient_id)
        try:
            after = int(request.query_params.get('after_id', 0))
            limit = int(request.query_params.get('limit', 100))
            if after < 0 or not 1 <= limit <= 500:
                raise ValueError()
        except (ValueError, TypeError):
            return Response({'detail': 'after_id must be nonnegative and limit between 1 and 500.'}, status=400)
        readings = list(SensorReading.objects.filter(collection_day__patient=patient, id__gt=after).order_by('id')[:limit + 1])
        has_more = len(readings) > limit
        readings = readings[:limit]
        return Response({'results': SensorReadingSerializer(readings, many=True).data,
                         'next_after_id': readings[-1].id if readings else after, 'has_more': has_more})


class DailySummaryView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, patient_id):
        patient = patient_for(request, patient_id)
        # Collection dates are the study's supplied calendar dates, not inferred from device time.
        qs = SensorReading.objects.filter(collection_day__patient=patient)
        if request.query_params.get('review') == 'approved':
            qs = qs.filter(review__status='approved')
        elif request.query_params.get('review', 'all') != 'all':
            return Response({'detail': 'review must be all or approved.'}, status=400)
        qs = qs.values('collection_day__date').annotate(
            reading_count=Count('id'), mean_hr=Avg('hr', filter=Q(validHR=1)),
            mean_spo2=Avg('spo2', filter=Q(validSPO2=1)), mean_body_temperature=Avg('bodyTemp'), mean_gsr=Avg('gsr')
        ).order_by('-collection_day__date')
        paginator = PageNumberPagination()
        return paginator.get_paginated_response(list(paginator.paginate_queryset(qs, request, view=self)))


class Echo:
    def write(self, value):
        return value


class ExportView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, patient_id):
        patient = patient_for(request, patient_id)
        fields = [field.attname for field in SensorReading._meta.concrete_fields]
        qs = SensorReading.objects.filter(collection_day__patient=patient).order_by('id').values_list(*fields)
        if request.query_params.get('review') == 'approved':
            qs = qs.filter(review__status='approved')
        elif request.query_params.get('review', 'all') != 'all':
            return Response({'detail': 'review must be all or approved.'}, status=400)
        writer = csv.writer(Echo())
        def rows():
            yield writer.writerow(fields)
            for row in qs.iterator(chunk_size=1000):
                yield writer.writerow(row)
        response = StreamingHttpResponse(rows(), content_type='text/csv')
        response['Content-Disposition'] = 'attachment; filename="sensor-readings.csv"'
        response['Cache-Control'] = 'no-store'
        return response


class SessionDetailView(RetrieveUpdateAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = SessionSerializer
    http_method_names = ['get', 'patch', 'head', 'options']

    def get_queryset(self):
        return AssessmentSession.objects.filter(patient=patient_for(self.request, self.kwargs['patient_id']))


from .models import ClinicalFollowUp


class FollowUpSerializer(serializers.ModelSerializer):
    class Meta:
        model = ClinicalFollowUp
        fields = ['id', 'summary', 'note', 'state', 'created_by', 'created_at', 'updated_at']
        read_only_fields = ['id', 'created_by', 'created_at', 'updated_at']


class FollowUpListView(ListCreateAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = FollowUpSerializer

    def get_queryset(self):
        return ClinicalFollowUp.objects.filter(patient=patient_for(self.request, self.kwargs['patient_id'])).order_by('-created_at', '-id')

    def perform_create(self, serializer):
        serializer.save(patient=patient_for(self.request, self.kwargs['patient_id']), created_by=self.request.user)


class FollowUpDetailView(RetrieveUpdateAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = FollowUpSerializer
    http_method_names = ['get', 'patch', 'head', 'options']

    def get_queryset(self):
        return ClinicalFollowUp.objects.filter(patient=patient_for(self.request, self.kwargs['patient_id']))
