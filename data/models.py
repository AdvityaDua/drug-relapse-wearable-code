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


class EMAForm(models.Model):
    title = models.CharField(max_length=160)
    instructions = models.TextField(blank=True, default='')
    questions = models.JSONField()
    study_days = models.JSONField()
    active = models.BooleanField(default=True)
    created_by = models.ForeignKey('users.User', on_delete=models.PROTECT)
    created_at = models.DateTimeField(auto_now_add=True)


class EMAResponse(models.Model):
    form = models.ForeignKey(EMAForm, on_delete=models.PROTECT, related_name='responses')
    patient = models.ForeignKey('users.Patient', on_delete=models.PROTECT, related_name='ema_responses')
    scheduled_day = models.PositiveIntegerField()
    scheduled_date = models.DateField()
    answers = models.JSONField()
    conducted_at = models.DateTimeField()
    recorded_at = models.DateTimeField(auto_now_add=True)
    recorded_by = models.ForeignKey('users.User', on_delete=models.PROTECT)

    class Meta:
        constraints = [models.UniqueConstraint(fields=['form', 'patient', 'scheduled_day'], name='unique_ema_form_patient_day')]


class ADARPDemoWindow(models.Model):
    """Historical public dataset examples, never linked to clinical patients."""
    participant_id = models.PositiveSmallIntegerField()
    center_epoch = models.PositiveBigIntegerField()
    features = models.JSONField()
    raw_signals = models.JSONField(null=True, blank=True)
    demo_patient = models.OneToOneField("users.Patient", null=True, blank=True, on_delete=models.PROTECT, related_name="adarp_research_window")
    source = models.CharField(max_length=80, default='ADARP Zenodo 6640290')

    class Meta:
        constraints = [models.UniqueConstraint(fields=['participant_id', 'center_epoch'], name='unique_adarp_demo_window')]
        ordering = ['participant_id', 'center_epoch']
