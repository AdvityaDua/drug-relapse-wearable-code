from unittest.mock import patch
from django.test import TestCase
from rest_framework.test import APIClient
from users.models import User
from data.models import ADARPDemoWindow


class DemoAccessTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.doctor = User.objects.create_user(username='doctor', email='doctor@example.test', password='unused', is_verified=True)
        self.nurse = User.objects.create_user(username='nurse', email='nurse@example.test', password='unused', is_verified=True, role='nurse')
        self.window = ADARPDemoWindow.objects.create(participant_id=108, center_epoch=1000000, features={})
        self.url = '/api/data/research/adarp-demo/'

    def test_doctor_only_and_missing_recording(self):
        self.assertEqual(self.client.get(self.url).status_code, 401)
        self.client.force_authenticate(self.nurse)
        self.assertEqual(self.client.get(self.url).status_code, 403)
        self.assertEqual(self.client.post(self.url + 'load/', {'participant_id': 108}, format='json').status_code, 403)
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.client.get(self.url).data['participants'][0]['participant_id'], 108)
        self.assertEqual(self.client.post(self.url, {'participant_id': 999}, format='json').status_code, 400)
        self.assertEqual(self.client.post(self.url, {'participant_id': 102}, format='json').status_code, 404)
        self.assertEqual(self.client.post(self.url, {'participant_id': 108}, format='json').status_code, 409)

    @patch('data.adarp_features.extract_from_raw', return_value={'feature': 1.0})
    @patch('data.adarp_features.read_raw')
    @patch('data.adarp_features.find_recording', return_value=('example', 1000000))
    def test_load_stores_samples_and_is_idempotent(self, _find, read_raw, _extract):
        read_raw.return_value = {'bvp': {'rate_hz': 64, 'values': [1.0]}, 'eda': {'rate_hz': 4, 'values': [2.0]}, 'tmp': {'rate_hz': 4, 'values': [3.0]}, 'ibi': {'values': [[1000000, 0.8]]}}
        self.client.force_authenticate(self.doctor)
        for _ in range(2):
            response = self.client.post(self.url + 'load/', {'participant_id': 108}, format='json')
            self.assertEqual(response.status_code, 200)
            self.assertEqual(response.data['sample_counts']['bvp'], 1)
        self.window.refresh_from_db()
        self.assertEqual(self.window.raw_signals, read_raw.return_value)
        self.assertEqual(ADARPDemoWindow.objects.count(), 1)

    @patch('data.adarp_features.extract_from_raw', return_value={'feature': 1.0})
    @patch('data.adarp_features.read_raw')
    @patch('data.adarp_features.find_recording', return_value=('example', 1000000))
    def test_demo_patient_and_paginated_research_samples(self, _find, read_raw, _extract):
        from django.test import override_settings
        from users.models import Patient
        from data.models import SensorReading
        read_raw.return_value = {'bvp': {'rate_hz': 64, 'values': list(range(105))}, 'eda': {'rate_hz': 4, 'values': [2.0]}, 'tmp': {'rate_hz': 4, 'values': [3.0]}, 'ibi': {'values': [[999701.5, 0.8]]}}
        self.client.force_authenticate(self.doctor)
        with override_settings(ADARP_CREATE_DEMO_PATIENTS=True):
            for _ in range(2):
                response = self.client.post(self.url + 'load/', {'participant_id': 108}, format='json')
                self.assertEqual(response.status_code, 200)
            patient_id = response.data['demo_patient_id']
            self.assertIsNotNone(patient_id)
            self.assertEqual(Patient.objects.count(), 1)
            self.assertEqual(SensorReading.objects.count(), 0)
            url = f'/api/data/patients/{patient_id}/research-recording/'
            first = self.client.get(url).data['recording']
            self.assertEqual(first['total'], 105)
            self.assertEqual(len(first['rows']), 50)
            self.assertEqual(first['next_offset'], 50)
            second = self.client.get(url + '?offset=50').data['recording']
            self.assertEqual(second['rows'][0]['value'], 50)
            self.assertEqual(second['previous_offset'], 0)
            ibi = self.client.get(url + '?stream=ibi').data['recording']
            self.assertEqual(ibi['rows'][0]['value'], 0.8)
            self.assertEqual(self.client.get(url + '?stream=unknown').status_code, 400)
            self.client.force_authenticate(self.nurse)
            self.assertEqual(self.client.get(url).status_code, 403)
