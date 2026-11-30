from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient
from users.models import Patient
from .models import DataCollectionDay, ReadingReviewEvent, SensorReading


class AuditFixTests(TestCase):
    def setUp(self):
        doctor = get_user_model().objects.create_user(username='a', email='a@example.com', password='pass')
        self.patient = Patient.objects.create(name='A', study_start_date='2026-01-01')
        self.day = DataCollectionDay.objects.create(patient=self.patient, date='2026-01-05')
        other = Patient.objects.create(name='B')
        self.other_day = DataCollectionDay.objects.create(patient=other, date='2026-01-05')
        self.client = APIClient()
        self.client.force_authenticate(doctor)
        self.base = f'/api/data/patients/{self.patient.pk}/'

    def upload(self, rows):
        return self.client.post(self.base + 'upload/', {'collection_day': self.day.pk, 'readings': rows}, format='json')

    def test_injection_and_invalid_fields(self):
        self.assertEqual(self.upload([{'time': 100, 'collection_day_id': self.other_day.pk}]).status_code, 400)
        self.assertEqual(self.upload([{'time': 100, 'hr': 'bad'}]).status_code, 400)
        self.assertEqual(self.upload([{'time': 100, 'id': 123}]).status_code, 400)
        self.assertEqual(SensorReading.objects.count(), 0)

    def test_duplicate_count(self):
        result = self.upload([{'time': 1}, {'time': 1}])
        self.assertEqual((result.data['count'], result.data['duplicates']), (2, 0))
        result = self.upload([{'time': 1}])
        self.assertEqual((result.data['count'], result.data['duplicates']), (1, 0))

    def test_study_day_and_batch_atomicity(self):
        self.assertEqual(self.client.get(self.base + 'days/').data[0]['study_day'], 5)
        one = SensorReading.objects.create(collection_day=self.day, time=1)
        two = SensorReading.objects.create(collection_day=self.day, time=2)
        other = SensorReading.objects.create(collection_day=self.other_day, time=3)
        url = self.base + 'records/batch-review/'
        self.assertEqual(self.client.post(url, {'record_ids': [one.id, other.id], 'status': 'approved'}, format='json').status_code, 404)
        self.assertEqual(ReadingReviewEvent.objects.count(), 0)
        self.assertEqual(self.client.post(url, {'record_ids': [one.id, two.id], 'status': 'approved'}, format='json').data['updated'], 2)
        self.assertEqual(ReadingReviewEvent.objects.count(), 2)
        self.assertEqual(self.client.get(self.base + 'dashboard/').data['approved_statistics']['reading_count'], 2)


from django.test import override_settings


class AccountPolicyTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.doctor = get_user_model().objects.create_user(username='unverified', email='u@example.com', password='Password123!')

    @override_settings(ALLOW_DOCTOR_REGISTRATION=False)
    def test_registration_disabled(self):
        result = self.client.post('/api/auth/register/', {}, format='json')
        self.assertEqual(result.status_code, 403)

    @override_settings(REQUIRE_VERIFIED_DOCTORS=True)
    def test_unverified_cannot_login(self):
        result = self.client.post('/api/auth/login/', {'email': self.doctor.email, 'password': 'Password123!'}, format='json')
        self.assertEqual(result.status_code, 400)
        self.doctor.is_verified = True
        self.doctor.save()
        result = self.client.post('/api/auth/login/', {'email': self.doctor.email, 'password': 'Password123!'}, format='json')
        self.assertEqual(result.status_code, 200)

    @override_settings(REQUIRE_VERIFIED_DOCTORS=True)
    def test_unverified_existing_token_cannot_access(self):
        from rest_framework_simplejwt.tokens import RefreshToken
        token = str(RefreshToken.for_user(self.doctor).access_token)
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {token}')
        self.assertEqual(self.client.get('/api/auth/profile/').status_code, 401)

    def test_rotated_refresh_token_cannot_be_reused(self):
        from rest_framework_simplejwt.tokens import RefreshToken
        token = str(RefreshToken.for_user(self.doctor))
        first = self.client.post('/api/auth/token/refresh/', {'refresh': token}, format='json')
        self.assertEqual(first.status_code, 200)
        second = self.client.post('/api/auth/token/refresh/', {'refresh': token}, format='json')
        self.assertEqual(second.status_code, 401)
