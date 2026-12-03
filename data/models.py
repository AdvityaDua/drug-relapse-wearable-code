from .ema_schema import validate_questionnaire
from django.db import models


class DataCollectionDay(models.Model):
    """
    Represents a single calendar day of data collection for a patient.
    Created by the doctor's mobile app before syncing readings for that day.
    Unique constraint on (patient, date) ensures one entry per patient per day.
    """

    patient = models.ForeignKey(
        'users.Patient',
        on_delete=models.CASCADE,
        related_name='collection_days',
    )
    date = models.DateField(
        help_text="The calendar date of data collection (YYYY-MM-DD)",
    )
    device_id = models.CharField(
        max_length=100,
        blank=True,
        null=True,
        help_text="Unique identifier of the wearable device used for this collection day",
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = 'data_collection_days'
        constraints = [
            models.UniqueConstraint(
                fields=['patient', 'date'],
                name='unique_patient_collection_day',
            ),
        ]
        indexes = [
            models.Index(fields=['patient', 'date'], name='idx_patient_date'),
        ]
        ordering = ['-date']

    def __str__(self):
        return f"CollectionDay(patient={self.patient_id}, date={self.date})"


class SensorReading(models.Model):
    """
    Single timestamped sensor reading from the wearable device.
    Contains all 35 sensor fields from the data collection pipeline.
    Linked to a DataCollectionDay; the patient is derived via collection_day.patient.
    Composite unique constraint on (collection_day, time) ensures idempotent syncs.
    """

    collection_day = models.ForeignKey(
        DataCollectionDay,
        on_delete=models.CASCADE,
        related_name='readings',
        help_text="The data collection day this reading belongs to",
    )

    # ── Timestamp ──────────────────────────────────────────────────────
    time = models.PositiveBigIntegerField(
        help_text="Unix Epoch timestamp in seconds",
    )

    # ── Galvanic Skin Response (TLA2022 ADC) ──────────────────────────
    gsr = models.SmallIntegerField(
        blank=True, null=True,
        help_text="GSR raw analog value",
    )

    # ── Body Temperature (MAX30205) ───────────────────────────────────
    bodyTemp = models.FloatField(
        blank=True, null=True,
        help_text="Clinical body temperature in Celsius",
    )

    # ── Heart Rate & SpO2 (MAX30102) ──────────────────────────────────
    hr = models.IntegerField(
        blank=True, null=True,
        help_text="Heart Rate in bpm",
    )
    validHR = models.SmallIntegerField(
        blank=True, null=True,
        help_text="Boolean flag: 1=reliable HR, 0=unreliable",
    )
    spo2 = models.IntegerField(
        blank=True, null=True,
        help_text="Blood Oxygen Saturation percentage",
    )
    validSPO2 = models.SmallIntegerField(
        blank=True, null=True,
        help_text="Boolean flag: 1=reliable SpO2, 0=unreliable",
    )

    # ── LSM6DSOX Accelerometer (m/s²) ─────────────────────────────────
    lsm6dsox_accel_x = models.FloatField(blank=True, null=True, help_text="Acceleration X")
    lsm6dsox_accel_y = models.FloatField(blank=True, null=True, help_text="Acceleration Y")
    lsm6dsox_accel_z = models.FloatField(blank=True, null=True, help_text="Acceleration Z")

    # ── LSM6DSOX Gyroscope (degrees/second) ───────────────────────────
    lsm6dsox_gyro_x = models.FloatField(blank=True, null=True, help_text="Angular velocity X")
    lsm6dsox_gyro_y = models.FloatField(blank=True, null=True, help_text="Angular velocity Y")
    lsm6dsox_gyro_z = models.FloatField(blank=True, null=True, help_text="Angular velocity Z")

    # ── LSM6DSOX Temperature ──────────────────────────────────────────
    lsm6dsox_temp = models.FloatField(blank=True, null=True, help_text="IMU temperature in Celsius")

    # ── Sync Metadata ─────────────────────────────────────────────────
    synced_at = models.DateTimeField(
        auto_now_add=True,
        help_text="Server-side timestamp when this reading was synced",
    )

    class Meta:
        db_table = 'sensor_readings'
        indexes = [
            models.Index(fields=['collection_day', 'time'], name='idx_collection_day_time'),
            models.Index(fields=['time'], name='idx_time'),
        ]
        ordering = ['-time']

    def __str__(self):
        return f"Reading(day={self.collection_day_id}, time={self.time})"


class ReadingReview(models.Model):
    """Current doctor review of a reading; sensor observations remain unchanged."""

    class Status(models.TextChoices):
        APPROVED = 'approved', 'Approved'
        DECLINED = 'declined', 'Declined'

    reading = models.OneToOneField(SensorReading, on_delete=models.CASCADE, related_name='review')
    status = models.CharField(max_length=10, choices=Status.choices)
    note = models.TextField(blank=True, default='')
    reviewed_by = models.ForeignKey('users.User', on_delete=models.PROTECT, related_name='reading_reviews')
    reviewed_at = models.DateTimeField()


class ReadingReviewEvent(models.Model):
    """Append-only history of explicit doctor decisions."""

    reading = models.ForeignKey(SensorReading, on_delete=models.CASCADE, related_name='review_events')
    status = models.CharField(max_length=10, choices=ReadingReview.Status.choices)
    note = models.TextField(blank=True, default='')
    reviewed_by = models.ForeignKey('users.User', on_delete=models.PROTECT, related_name='reading_review_events')
    reviewed_at = models.DateTimeField()

    class Meta:
        ordering = ['-reviewed_at', '-id']


class IngestionGate(models.Model):
    """Singleton used to serialize API reading inserts in commit order."""
    id = models.PositiveSmallIntegerField(primary_key=True, default=1, editable=False)


class AssessmentSession(models.Model):
    patient = models.ForeignKey('users.Patient', on_delete=models.CASCADE, related_name='assessment_sessions')
    scheduled_date = models.DateField(null=True, blank=True)
    completed_at = models.DateTimeField(null=True, blank=True)
    label = models.CharField(max_length=120)
    context = models.JSONField(default=dict, blank=True)
    created_by = models.ForeignKey('users.User', on_delete=models.PROTECT)
    created_at = models.DateTimeField(auto_now_add=True)


class ConsentEvent(models.Model):
    patient = models.ForeignKey('users.Patient', on_delete=models.CASCADE, related_name='consent_events')
    status = models.CharField(max_length=16, choices=[('documented', 'Documented'), ('withdrawn', 'Withdrawn')])
    protocol_version = models.CharField(max_length=80)
    recorded_at = models.DateTimeField(auto_now_add=True)
    recorded_by = models.ForeignKey('users.User', on_delete=models.PROTECT)
    note = models.TextField(blank=True, default='')


class PatientAuditEvent(models.Model):
    patient = models.ForeignKey('users.Patient', on_delete=models.PROTECT, related_name='audit_events')
    actor = models.ForeignKey('users.User', null=True, on_delete=models.PROTECT)
    action = models.CharField(max_length=100)
    recorded_at = models.DateTimeField(auto_now_add=True)


class ClinicalFollowUp(models.Model):
    """A manually entered follow-up item; it does not send notifications."""
    patient = models.ForeignKey('users.Patient', on_delete=models.CASCADE, related_name='follow_ups')
    summary = models.CharField(max_length=255)
    note = models.TextField(blank=True, default='')
    state = models.CharField(max_length=16, choices=[('open', 'Open'), ('resolved', 'Resolved')], default='open')
    created_by = models.ForeignKey('users.User', on_delete=models.PROTECT)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)


class MobileUploadBatch(models.Model):
    """Durable receipt for retry-safe mobile upload batches."""
    patient = models.ForeignKey('users.Patient', on_delete=models.CASCADE)
    batch_key = models.CharField(max_length=160)
    payload_hash = models.CharField(max_length=64)
    count = models.PositiveIntegerField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=['patient', 'batch_key'], name='unique_mobile_upload_batch')]


class EMAQuestionnaire(models.Model):
    """Versioned questionnaire definition assigned explicitly to patients."""
    title = models.CharField(max_length=200)
    version = models.CharField(max_length=64)
    questions = models.JSONField(default=list, validators=[validate_questionnaire])
    patients = models.ManyToManyField('users.Patient', related_name='ema_questionnaires', blank=True)
    is_active = models.BooleanField(default=False)
    available_to_all = models.BooleanField(default=False)

    def __str__(self):
        return f'{self.title} (v{self.version})'

    class Meta:
        constraints = [models.UniqueConstraint(fields=['title', 'version'], name='unique_ema_questionnaire_version')]


class EMASubmission(models.Model):
    submission_id = models.UUIDField(unique=True)
    patient = models.ForeignKey('users.Patient', on_delete=models.PROTECT, related_name='ema_submissions')
    questionnaire = models.ForeignKey(EMAQuestionnaire, on_delete=models.PROTECT, related_name='submissions')
    questionnaire_snapshot = models.JSONField()
    answers = models.JSONField()
    completed_at = models.DateTimeField()
    received_at = models.DateTimeField(auto_now_add=True)
    recorded_by = models.ForeignKey('users.User', on_delete=models.PROTECT)
