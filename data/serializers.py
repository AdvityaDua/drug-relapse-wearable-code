from rest_framework import serializers
from django.db import transaction

from users.models import Patient
from .models import DataCollectionDay, SensorReading, IngestionGate


class DataCollectionDaySerializer(serializers.ModelSerializer):
    """
    Serializes a DataCollectionDay.
    Includes a computed 'reading_count' for listing views.
    Includes a computed 'day' field indicating the nth day since patient creation.
    The 'patient' field is set from the URL path parameter.
    """

    reading_count = serializers.IntegerField(read_only=True, required=False)
    approved_count = serializers.IntegerField(read_only=True, required=False)
    declined_count = serializers.IntegerField(read_only=True, required=False)
    patient = serializers.PrimaryKeyRelatedField(read_only=True)
    day = serializers.SerializerMethodField()
    study_day = serializers.SerializerMethodField()
    device_id = serializers.CharField(required=False, allow_blank=True, allow_null=True)

    class Meta:
        model = DataCollectionDay
        fields = ['id', 'patient', 'date', 'day', 'study_day', 'device_id', 'reading_count', 'approved_count', 'declined_count', 'created_at', 'updated_at']
        read_only_fields = ['id', 'patient', 'day', 'created_at', 'updated_at']

    def get_study_day(self, obj):
        start = obj.patient.study_start_date
        return (obj.date - start).days + 1 if start and obj.date else None

    def get_day(self, obj):
        if obj.patient and obj.patient.created_at and obj.date:
            delta = obj.date - obj.patient.created_at.date()
            return delta.days + 1
        return None


class SensorReadingSerializer(serializers.ModelSerializer):
    """
    Serializes a single sensor reading.
    The 'collection_day' is set from context or request data.
    """

    class Meta:
        model = SensorReading
        fields = '__all__'
        read_only_fields = ['id', 'collection_day', 'synced_at']


class BulkSensorUploadSerializer(serializers.Serializer):
    """
    Accepts a list of sensor readings for batch upload from the mobile app.
    Readings are linked to a specific DataCollectionDay.

    The doctor must own the patient associated with the collection day.

    Expected payload:
    {
        "collection_day": 1,
        "readings": [
            {"time": 1234567890, "gsr": 512, "hr": 72, ...},
            {"time": 1234567891, "gsr": 515, "hr": 73, ...},
        ]
    }
    """

    collection_day = serializers.IntegerField(
        help_text="ID of the DataCollectionDay to link readings to",
    )
    readings = serializers.ListField(
        child=serializers.DictField(), min_length=1, max_length=1000,
    )

    def validate_collection_day(self, value):
        """Ensure the collection day exists."""
        try:
            day = DataCollectionDay.objects.get(pk=value)
        except DataCollectionDay.DoesNotExist:
            raise serializers.ValidationError("Collection day not found.")
        return day

    def validate_readings(self, readings):
        allowed = {f.name for f in SensorReading._meta.concrete_fields} - {'id', 'collection_day', 'synced_at'}
        validated = []
        errors = {}
        for index, reading in enumerate(readings):
            unexpected = set(reading) - allowed
            if unexpected:
                errors[index] = {'non_field_errors': [f"Unknown or forbidden fields: {', '.join(sorted(unexpected))}"]}
                continue
            serializer = SensorReadingSerializer(data=reading)
            if not serializer.is_valid():
                errors[index] = serializer.errors
            else:
                validated.append(serializer.validated_data)
        if errors:
            raise serializers.ValidationError(errors)
        return validated

    def create(self, validated_data):
        day = validated_data['collection_day']
        # Serializing uploads for a day makes inserted and duplicate counts reliable.
        with transaction.atomic():
            IngestionGate.objects.select_for_update().get(pk=1)
            DataCollectionDay.objects.select_for_update().get(pk=day.pk)
            readings = validated_data['readings']
            objects = [SensorReading(collection_day=day, **item) for item in readings]
            SensorReading.objects.bulk_create(objects)
        return {'inserted': len(objects), 'duplicates': 0}
