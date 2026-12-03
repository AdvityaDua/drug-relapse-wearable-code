from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient

from .models import DataCollectionDay, ReadingReviewEvent, SensorReading
from users.models import Patient


class RecordReviewTests(TestCase):
    def setUp(self):
        User = get_user_model()
        self.doctor = User.objects.create_user(username='reviewer', email='reviewer@example.com', password='pass')
        self.colleague = User.objects.create_user(username='colleague', email='colleague@example.com', password='pass')
        self.outsider = User.objects.create_user(username='outsider', email='outsider@example.com', password='pass')
        self.patient = Patient.objects.create(name='Patient')
        self.day = DataCollectionDay.objects.create(patient=self.patient, date='2026-01-01')
        self.reading = SensorReading.objects.create(collection_day=self.day, time=100, hr=70)
        self.other = SensorReading.objects.create(collection_day=self.day, time=200, hr=80)
        self.url = f'/api/data/patients/{self.patient.pk}/records/'
        self.detail = f'{self.url}{self.reading.pk}/'
        self.client = APIClient()
        self.client.force_authenticate(self.doctor)

    def test_list_filter_and_detail_pending(self):
        result = self.client.get(self.url, {'status': 'pending', 'day_id': self.day.pk, 'from_time': 100, 'to_time': 100})
        self.assertEqual(result.status_code, 200)
        self.assertEqual(result.data['count'], 1)
        self.assertEqual(result.data['results'][0]['review']['status'], 'pending')
        self.assertEqual(self.client.get(self.detail).data['review_history'], [])
        self.assertEqual(self.client.get(self.url, {'status': 'bad'}).status_code, 400)
        self.assertEqual(self.client.get(self.url, {'from_time': 201, 'to_time': 200}).status_code, 400)

    def test_decisions_are_shared_and_preserve_history_and_sensor_data(self):
        response = self.client.post(self.detail + 'review/', {'status': 'approved', 'note': 'Looks usable'}, format='json')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['reviewed_by'], self.doctor.pk)
        self.client.force_authenticate(self.colleague)
        response = self.client.post(self.detail + 'review/', {'status': 'declined', 'note': 'Review again'}, format='json')
        self.assertEqual(response.data['reviewed_by'], self.colleague.pk)
        record = self.client.get(self.detail).data
        self.assertEqual(record['review']['status'], 'declined')
        self.assertEqual(len(record['review_history']), 2)
        self.assertEqual(record['hr'], 70)
        self.assertEqual(self.client.get(self.url, {'status': 'declined'}).data['count'], 1)
        self.assertEqual(self.client.get(self.url, {'status': 'pending'}).data['count'], 1)
        self.assertEqual(ReadingReviewEvent.objects.count(), 2)

    def test_auth_scope_invalid_payload_and_inactive(self):
        self.assertEqual(self.client.post(self.detail + 'review/', {'status': 'pending'}, format='json').status_code, 400)
        self.assertEqual(ReadingReviewEvent.objects.count(), 0)
        self.client.force_authenticate(self.outsider)
        for url in (self.url, self.detail):
            self.assertEqual(self.client.get(url).status_code, 200)
        self.assertEqual(self.client.post(self.detail + 'review/', {'status': 'approved'}, format='json').status_code, 200)
        self.client.force_authenticate(self.doctor)
        self.patient.is_active = False
        self.patient.save()
        self.assertEqual(self.client.get(self.url).status_code, 404)
        self.assertEqual(self.client.post(self.detail + 'review/', {'status': 'approved'}, format='json').status_code, 404)
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(self.url).status_code, 401)

    def test_review_entire_day_including_more_than_batch_limit(self):
        SensorReading.objects.bulk_create([
            SensorReading(collection_day=self.day, time=1000 + i) for i in range(501)
        ])
        url = f'/api/data/patients/{self.patient.pk}/days/{self.day.pk}/review/'
        result = self.client.post(url, {'status': 'approved', 'note': 'Complete day'}, format='json')
        self.assertEqual(result.status_code, 200)
        self.assertEqual(result.data['updated'], 503)
        self.assertEqual(ReadingReviewEvent.objects.count(), 503)
        day = self.client.get(f'/api/data/patients/{self.patient.pk}/days/').data[0]
        self.assertEqual(day['approved_count'], 503)
        SensorReading.objects.create(collection_day=self.day, time=9999)
        day = self.client.get(f'/api/data/patients/{self.patient.pk}/days/').data[0]
        self.assertEqual(day['reading_count'] - day['approved_count'] - day['declined_count'], 1)
        result = self.client.post(url, {'status': 'declined'}, format='json')
        self.assertEqual(result.data['updated'], 504)
        self.assertEqual(ReadingReviewEvent.objects.count(), 1007)

    def test_day_review_rejects_wrong_patient_empty_and_invalid(self):
        other = Patient.objects.create(name='Other')
        url = f'/api/data/patients/{other.pk}/days/{self.day.pk}/review/'
        self.assertEqual(self.client.post(url, {'status': 'approved'}, format='json').status_code, 404)
        empty = DataCollectionDay.objects.create(patient=other, date='2026-01-02')
        url = f'/api/data/patients/{other.pk}/days/{empty.pk}/review/'
        self.assertEqual(self.client.post(url, {'status': 'approved'}, format='json').status_code, 400)
        self.assertEqual(self.client.post(url, {'status': 'pending'}, format='json').status_code, 400)
