"""Doctor-facing sensor record inspection and review endpoints."""
from django.db import transaction
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import serializers
from rest_framework.generics import ListAPIView
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import DataCollectionDay, ReadingReview, ReadingReviewEvent, SensorReading
from .serializers import SensorReadingSerializer
from .views import get_patient


class ReviewSerializer(serializers.ModelSerializer):
    reviewed_by = serializers.IntegerField(source='reviewed_by_id', read_only=True)

    class Meta:
        model = ReadingReview
        fields = ['status', 'note', 'reviewed_by', 'reviewed_at']
        read_only_fields = fields


class ReviewEventSerializer(serializers.ModelSerializer):
    reviewed_by = serializers.IntegerField(source='reviewed_by_id', read_only=True)

    class Meta:
        model = ReadingReviewEvent
        fields = ['id', 'status', 'note', 'reviewed_by', 'reviewed_at']
        read_only_fields = fields


class RecordSerializer(SensorReadingSerializer):
    review = serializers.SerializerMethodField()

    class Meta(SensorReadingSerializer.Meta):
        fields = '__all__'

    def get_review(self, obj):
        review = getattr(obj, 'review', None)
        return ReviewSerializer(review).data if review else {
            'status': 'pending', 'note': '', 'reviewed_by': None, 'reviewed_at': None,
        }


class RecordFilterSerializer(serializers.Serializer):
    status = serializers.ChoiceField(choices=['pending', 'approved', 'declined'], required=False)
    day_id = serializers.IntegerField(min_value=1, required=False)
    from_time = serializers.IntegerField(min_value=0, required=False)
    to_time = serializers.IntegerField(min_value=0, required=False)

    def validate(self, attrs):
        if 'from_time' in attrs and 'to_time' in attrs and attrs['from_time'] > attrs['to_time']:
            raise serializers.ValidationError({'to_time': 'Must be greater than or equal to from_time.'})
        return attrs


class RecordListView(ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = RecordSerializer

    def get_queryset(self):
        patient = get_patient(self.kwargs['patient_id'])
        if patient is None:
            from rest_framework.exceptions import NotFound
            raise NotFound('Patient not found.')
        filters = RecordFilterSerializer(data=self.request.query_params)
        filters.is_valid(raise_exception=True)
        values = filters.validated_data
        records = SensorReading.objects.filter(collection_day__patient=patient).select_related('review')
        if 'day_id' in values:
            records = records.filter(collection_day_id=values['day_id'])
        if 'from_time' in values:
            records = records.filter(time__gte=values['from_time'])
        if 'to_time' in values:
            records = records.filter(time__lte=values['to_time'])
        if values.get('status') == 'pending':
            records = records.filter(review__isnull=True)
        elif 'status' in values:
            records = records.filter(review__status=values['status'])
        return records.order_by('-time', '-id')


def get_record(request, patient_id, record_id, lock=False):
    patient = get_patient(patient_id)
    if patient is None:
        from rest_framework.exceptions import NotFound
        raise NotFound('Patient not found.')
    qs = SensorReading.objects.filter(collection_day__patient=patient)
    if lock:
        qs = qs.select_for_update()
    return get_object_or_404(qs, pk=record_id)


class RecordDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, patient_id, record_id):
        record = get_record(request, patient_id, record_id)
        response = dict(RecordSerializer(record).data)
        response['review_history'] = ReviewEventSerializer(record.review_events.all(), many=True).data
        return Response(response)


class DecisionSerializer(serializers.Serializer):
    status = serializers.ChoiceField(choices=ReadingReview.Status.choices)
    note = serializers.CharField(required=False, allow_blank=True, max_length=2000, default='')


class RecordReviewView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, patient_id, record_id):
        with transaction.atomic():
            record = get_record(request, patient_id, record_id, lock=True)
            serializer = DecisionSerializer(data=request.data)
            serializer.is_valid(raise_exception=True)
            decision = serializer.validated_data
            reviewed_at = timezone.now()
            review, _ = ReadingReview.objects.update_or_create(
                reading=record,
                defaults={**decision, 'reviewed_by': request.user, 'reviewed_at': reviewed_at},
            )
            ReadingReviewEvent.objects.create(
                reading=record, **decision, reviewed_by=request.user, reviewed_at=reviewed_at,
            )
        return Response(ReviewSerializer(review).data)


# Future AI prediction integration: implement only after Rajindra data collection
# has been completed successfully and an appropriate model has been validated.
# No prediction endpoint, model inference, or risk score is active at present.


class BatchDecisionSerializer(DecisionSerializer):
    record_ids = serializers.ListField(child=serializers.IntegerField(min_value=1), min_length=1, max_length=500)

    def validate_record_ids(self, value):
        if len(value) != len(set(value)):
            raise serializers.ValidationError('Duplicate IDs are not allowed.')
        return value


class BatchRecordReviewView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, patient_id):
        patient = get_patient(patient_id)
        if patient is None:
            from rest_framework.exceptions import NotFound
            raise NotFound('Patient not found.')
        serializer = BatchDecisionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        ids = values['record_ids']
        with transaction.atomic():
            records = list(SensorReading.objects.select_for_update().filter(
                collection_day__patient=patient, id__in=ids,
            ).order_by('id'))
            if len(records) != len(ids):
                from rest_framework.exceptions import NotFound
                raise NotFound('One or more records were not found.')
            reviewed_at = timezone.now()
            for record in records:
                ReadingReview.objects.update_or_create(reading=record, defaults={
                    'status': values['status'], 'note': values['note'],
                    'reviewed_by': request.user, 'reviewed_at': reviewed_at,
                })
            ReadingReviewEvent.objects.bulk_create([
                ReadingReviewEvent(reading=record, status=values['status'], note=values['note'],
                                   reviewed_by=request.user, reviewed_at=reviewed_at)
                for record in records
            ])
        return Response({'updated': len(records), 'status': values['status'], 'reviewed_at': reviewed_at})


class CollectionDayReviewView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, patient_id, pk):
        patient = get_patient(patient_id)
        if patient is None:
            from rest_framework.exceptions import NotFound
            raise NotFound('Patient not found.')
        serializer = DecisionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        decision = serializer.validated_data
        with transaction.atomic():
            day = get_object_or_404(DataCollectionDay.objects.select_for_update(), pk=pk, patient=patient)
            records = list(SensorReading.objects.select_for_update().filter(collection_day=day).order_by('id'))
            if not records:
                return Response({'detail': 'This day has no readings to review.'}, status=400)
            reviewed_at = timezone.now()
            for record in records:
                ReadingReview.objects.update_or_create(reading=record, defaults={
                    **decision, 'reviewed_by': request.user, 'reviewed_at': reviewed_at,
                })
            ReadingReviewEvent.objects.bulk_create([
                ReadingReviewEvent(reading=record, **decision, reviewed_by=request.user, reviewed_at=reviewed_at)
                for record in records
            ], batch_size=500)
        return Response({'updated': len(records), 'status': decision['status'], 'reviewed_at': reviewed_at})
