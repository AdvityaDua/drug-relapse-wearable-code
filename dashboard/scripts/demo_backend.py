"""Isolated, local-only demonstration server. Never opens the configured production DB."""
import os
import sys
import tempfile
import secrets
import json
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
os.environ['DJANGO_DEBUG'] = 'true'
os.environ.setdefault('DATABASE_URL', 'postgresql://unused:unused@localhost/unused')
from django.conf import settings
from backend import settings as base

values = {key: getattr(base, key) for key in dir(base) if key.isupper()}
values.update(
    DATABASES={'default': {'ENGINE': 'django.db.backends.sqlite3', 'NAME': str(Path(tempfile.mkdtemp(prefix='nudge-demo-')) / 'demo.sqlite3')}},
    SECRET_KEY=secrets.token_urlsafe(64),
    DEBUG=True, SECURE_SSL_REDIRECT=False, ALLOWED_HOSTS=['127.0.0.1', 'localhost', 'testserver'],
    REQUIRE_VERIFIED_DOCTORS=True, ALLOW_DOCTOR_REGISTRATION=False,
    MAILERS={'default': {'BACKEND': 'django.core.mail.backends.console.EmailBackend'}},
)
settings.configure(**values)
import django
django.setup()
from django.core.management import call_command
from django.contrib.auth import get_user_model
from users.models import Patient
from data.models import DataCollectionDay, SensorReading, ReadingReview, ReadingReviewEvent, IngestionGate, AssessmentSession, ConsentEvent, ClinicalFollowUp, EMAForm
from django.utils import timezone

call_command('migrate', verbosity=0)
user = get_user_model().objects.create_user(username='demo.clinician', email='demo.clinician@example.test', password='NudgeTest2026!', first_name='Demo', last_name='Clinician', is_verified=True, is_staff=True)
get_user_model().objects.create_user(username='demo.nurse', email='demo.nurse@example.test', password='NudgeTest2026!', first_name='Demo', last_name='Nurse', is_verified=True, role='nurse')
EMAForm.objects.create(created_by=user, **json.loads((Path(__file__).parent / 'ema_demo.json').read_text()))
today = date.today()
for i, name in enumerate(['Aman · Sample', 'Meera · Sample', 'Arjun · Sample', 'Simran · Sample', 'Rohan · Sample', 'Priya · Sample', 'Karan · Sample', 'Jasleen · Sample']):
    patient = Patient.objects.create(name=name, gender='female' if i % 2 else 'male', date_of_birth=date(1985+i, 3, 15), substance_type=['alcohol','opioids','tobacco','cannabis'][i % 4], device_id=f'NUDGE-{i+1:03d}', study_start_date=today-timedelta(days=20), admission_date=today-timedelta(days=20), diagnosis_notes='Synthetic demonstration record. No real patient information.', notes='Local demo data only.')
    for offset in [20, 16, 12, 6, 0]:
        day = DataCollectionDay.objects.create(patient=patient, date=today-timedelta(days=offset), device_id=patient.device_id)
        for j in range(6):
            reading = SensorReading.objects.create(collection_day=day, time=int(timezone.now().timestamp())-3600-offset*86400+j*60+i, hr=68+i+j+offset%7, validHR=0 if j==5 else 1, spo2=96+j%3, validSPO2=1, bodyTemp=34.1+i*.1+j*.06+offset*.015, gsr=450+i*10+j*8+offset*2, lsm6dsox_accel_x=.2+j*.1, lsm6dsox_accel_y=.3, lsm6dsox_accel_z=9.8, lsm6dsox_gyro_x=.1, lsm6dsox_gyro_y=.2, lsm6dsox_gyro_z=.15, lsm6dsox_temp=29.2)
            if j<4:
                values={'status':'approved' if j<3 else 'declined', 'note':'Synthetic review for demonstration.', 'reviewed_by':user, 'reviewed_at':timezone.now()}
                ReadingReview.objects.create(reading=reading, **values)
                ReadingReviewEvent.objects.create(reading=reading, **values)
    AssessmentSession.objects.create(patient=patient, label='Day 21 assessment', scheduled_date=today, context={'notes':'Discuss observations during the scheduled session.'}, created_by=user)
    ConsentEvent.objects.create(patient=patient, status='documented', protocol_version='DEMO-v1', note='Synthetic consent entry; not a legal consent document.', recorded_by=user)
    ClinicalFollowUp.objects.create(patient=patient, summary='Review recent observations', note='Synthetic follow-up item.', created_by=user)
import chatbot.views
chatbot.views.get_chat_completion = lambda messages: 'Local demo response: this is a synthetic wellness conversation. No language model was contacted, and I cannot access patient readings.'
print('LOCAL SYNTHETIC DEMO — demo.clinician@example.test / NudgeTest2026!', flush=True)
call_command('runserver', '127.0.0.1:8765', use_reloader=False)
