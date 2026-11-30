from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient
from users.models import Patient
from .models import DataCollectionDay, PatientAuditEvent


class StudyWorkflowTests(TestCase):
    def setUp(self):
        User = get_user_model()
        self.doctor = User.objects.create_user(username='one', email='one@example.com', password='pass')
        self.other = User.objects.create_user(username='two', email='two@example.com', password='pass')
        self.patient = Patient.objects.create(name='Subject')
        self.day = DataCollectionDay.objects.create(patient=self.patient, date='2026-01-01')
        self.client = APIClient()
        self.client.force_authenticate(self.doctor)
        self.base = f'/api/data/patients/{self.patient.pk}/'

    def test_late_data_sync_and_scope(self):
        def upload(timestamp):
            return self.client.post(self.base + 'upload/', {'collection_day': self.day.pk, 'readings': [{'time': timestamp}]}, format='json')
        self.assertEqual(upload(200).status_code, 201)
        first = self.client.get(self.base + 'ingestion-sync/').data
        self.assertEqual(first['results'][0]['time'], 200)
        self.assertEqual(upload(100).status_code, 201)
        second = self.client.get(self.base + f"ingestion-sync/?after_id={first['next_after_id']}").data
        self.assertEqual(second['results'][0]['time'], 100)
        self.client.force_authenticate(self.other)
        self.assertEqual(self.client.get(self.base + 'ingestion-sync/').status_code, 200)

    def test_session_consent_and_audit(self):
        result = self.client.post(self.base + 'sessions/', {'label': 'Session 1', 'context': {'mood': 'recorded'}}, format='json')
        self.assertEqual(result.status_code, 201)
        result = self.client.post(self.base + 'consent/', {'status': 'documented', 'protocol_version': 'v1'}, format='json')
        self.assertEqual(result.status_code, 201)
        self.assertTrue(PatientAuditEvent.objects.filter(patient=self.patient, action__startswith='POST').exists())
        self.client.force_authenticate(self.other)
        self.assertEqual(self.client.get(self.base + 'consent/').status_code, 200)

    def test_export_summary_scoped(self):
        self.assertEqual(self.client.get(self.base + 'daily-summary/').status_code, 200)
        self.assertEqual(self.client.get(self.base + 'export/').status_code, 200)
        self.client.force_authenticate(self.other)
        self.assertEqual(self.client.get(self.base + 'export/').status_code, 200)

    def test_shared_follow_up(self):
        self.client.force_authenticate(self.other)
        result = self.client.post(self.base + 'follow-ups/', {'summary': 'Review later'}, format='json')
        self.assertEqual(result.status_code, 201)
        self.assertEqual(result.data['state'], 'open')
