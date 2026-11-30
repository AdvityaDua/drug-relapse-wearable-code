"""Read-only doctor dashboard views based on recorded observations."""
from django.db.models import Count, Max, Min, Avg, Q
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from users.models import Patient
from .models import DataCollectionDay, SensorReading
from .serializers import SensorReadingSerializer


class DashboardOverviewView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        patients = Patient.objects.filter(is_active=True)
        days = DataCollectionDay.objects.filter(patient__in=patients)
        readings = SensorReading.objects.filter(collection_day__patient__in=patients)
        return Response({
            'active_patients': patients.count(),
            'patients_with_readings': patients.filter(collection_days__readings__isnull=False).distinct().count(),
            'collection_days': days.count(),
            'readings': readings.count(),
            'review_counts': readings.aggregate(
                pending=Count('id', filter=Q(review__isnull=True)),
                approved=Count('id', filter=Q(review__status='approved')),
                declined=Count('id', filter=Q(review__status='declined')),
            ),
            'latest_reading_time': readings.aggregate(value=Max('time'))['value'],
            'latest_sync_at': readings.aggregate(value=Max('synced_at'))['value'],
        })


class PatientDashboardView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, patient_id):
        patient = Patient.objects.filter(pk=patient_id, is_active=True).first()
        if patient is None:
            return Response({'message': 'Patient not found.'}, status=404)
        readings = SensorReading.objects.filter(collection_day__patient=patient)
        latest = readings.order_by('-time', '-id').first()
        stats = readings.aggregate(
            reading_count=Count('id'), first_reading_time=Min('time'),
            last_reading_time=Max('time'), last_sync_at=Max('synced_at'),
            mean_hr=Avg('hr', filter=Q(validHR=1)),
            mean_spo2=Avg('spo2', filter=Q(validSPO2=1)),
            mean_body_temperature=Avg('bodyTemp'), mean_gsr=Avg('gsr'),
            valid_hr_count=Count('hr', filter=Q(validHR=1)),
            valid_spo2_count=Count('spo2', filter=Q(validSPO2=1)),
        )
        return Response({
            'patient_id': patient.pk,
            'collection_days': DataCollectionDay.objects.filter(patient=patient).count(),
            'statistics': stats,
            'approved_statistics': readings.filter(review__status='approved').aggregate(
                reading_count=Count('id'),
                mean_hr=Avg('hr', filter=Q(validHR=1)),
                mean_spo2=Avg('spo2', filter=Q(validSPO2=1)),
                mean_body_temperature=Avg('bodyTemp'), mean_gsr=Avg('gsr'),
            ),
            'review_counts': readings.aggregate(
                pending=Count('id', filter=Q(review__isnull=True)),
                approved=Count('id', filter=Q(review__status='approved')),
                declined=Count('id', filter=Q(review__status='declined')),
            ),
            'latest_reading': SensorReadingSerializer(latest).data if latest else None,
        })
