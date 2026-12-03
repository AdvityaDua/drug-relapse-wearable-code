from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient
from users.models import Patient
from .models import DataCollectionDay, SensorReading


class MobileUploadTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.client.force_authenticate(get_user_model().objects.create_user(username='doctor', email='doctor@example.com', password='pass'))
        self.patient = Patient.objects.create(name='Test')
        self.day = DataCollectionDay.objects.create(patient=self.patient, date='2026-01-01')
        self.url = f'/api/data/patients/{self.patient.pk}/mobile-upload/'
        self.payload = {'batch_key': 'session:123:row:1', 'collection_day': self.day.pk, 'readings': [{'time': 1767225600, 'hr': 70}]}

    def test_retry_is_safe_and_key_conflict_is_rejected(self):
        self.assertEqual(self.client.post(self.url, self.payload, format='json').status_code, 201)
        replay = self.client.post(self.url, self.payload, format='json')
        self.assertEqual(replay.status_code, 200)
        self.assertTrue(replay.data['replayed'])
        self.assertEqual(SensorReading.objects.count(), 1)
        self.payload['readings'][0]['hr'] = 99
        self.assertEqual(self.client.post(self.url, self.payload, format='json').status_code, 409)
        self.assertEqual(SensorReading.objects.count(), 1)

    def test_rejects_invalid_readings_and_wrong_patient(self):
        self.payload['readings'][0]['forbidden'] = 1
        self.assertEqual(self.client.post(self.url, self.payload, format='json').status_code, 400)
        self.assertEqual(SensorReading.objects.count(), 0)
        del self.payload['readings'][0]['forbidden']
        other = Patient.objects.create(name='Other')
        self.payload['collection_day'] = DataCollectionDay.objects.create(patient=other, date='2026-01-01').pk
        self.assertEqual(self.client.post(self.url, self.payload, format='json').status_code, 400)
        self.assertEqual(SensorReading.objects.count(), 0)
