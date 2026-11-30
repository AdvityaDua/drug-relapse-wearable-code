from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient

from data.models import DataCollectionDay, SensorReading
from users.models import Patient


class DashboardTests(TestCase):
    def setUp(self):
        user = get_user_model()
        self.doctor = user.objects.create_user(username='one', email='one@example.com', password='test')
        other = user.objects.create_user(username='two', email='two@example.com', password='test')
        self.patient = Patient.objects.create(name='Patient')
        self.other_patient = Patient.objects.create(name='Other')
        day = DataCollectionDay.objects.create(patient=self.patient, date='2026-01-01')
        SensorReading.objects.create(collection_day=day, time=100, hr=80, validHR=1, spo2=98, validSPO2=1)
        SensorReading.objects.create(collection_day=day, time=101, hr=200, validHR=0, spo2=70, validSPO2=0)
        other_day = DataCollectionDay.objects.create(patient=self.other_patient, date='2026-01-01')
        SensorReading.objects.create(collection_day=other_day, time=102)
        self.client = APIClient()
        self.client.force_authenticate(self.doctor)

    def test_overview_is_scoped_to_active_patients(self):
        response = self.client.get('/api/data/dashboard/')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['active_patients'], 2)
        self.assertEqual(response.data['readings'], 3)
        self.assertEqual(response.data['latest_reading_time'], 102)
        self.patient.is_active = False
        self.patient.save()
        self.assertEqual(self.client.get('/api/data/dashboard/').data['readings'], 1)

    def test_patient_dashboard_filters_invalid_measurements(self):
        response = self.client.get(f'/api/data/patients/{self.patient.pk}/dashboard/')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['statistics']['mean_hr'], 80)
        self.assertEqual(response.data['statistics']['mean_spo2'], 98)
        self.assertEqual(response.data['latest_reading']['time'], 101)
        self.assertEqual(self.client.get(f'/api/data/patients/{self.other_patient.pk}/dashboard/').status_code, 200)

    def test_empty_and_unauthenticated(self):
        SensorReading.objects.filter(collection_day__patient=self.patient).delete()
        response = self.client.get(f'/api/data/patients/{self.patient.pk}/dashboard/')
        self.assertIsNone(response.data['latest_reading'])
        self.assertIsNone(response.data['statistics']['mean_hr'])
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get('/api/data/dashboard/').status_code, 401)
