from django.test import TestCase, override_settings
from django.core.cache import cache
from rest_framework.test import APIClient
from users.models import User, Patient
from .models import EMAResponse


@override_settings(REQUIRE_VERIFIED_DOCTORS=True)
class EMATests(TestCase):
    def setUp(self):
        cache.clear()
        self.doctor = User.objects.create_user(username='doc', email='doc@example.com', password='test-pass-123', is_verified=True)
        self.nurse = User.objects.create_user(username='nurse', email='nurse@example.com', password='test-pass-123', is_verified=True, role='nurse')
        self.patient = Patient.objects.create(name='Sample', admission_date='2026-01-10', diagnosis_notes='private')
        self.client = APIClient()
        self.login(self.doctor)
        self.questions = [
            {'id': 'text', 'label': 'Note', 'type': 'short', 'required': True},
            {'id': 'scale', 'label': 'Scale', 'type': 'range', 'min': 0, 'max': 5, 'required': True},
            {'id': 'single', 'label': 'One', 'type': 'single', 'options': ['A', 'B'], 'required': True},
            {'id': 'multi', 'label': 'Many', 'type': 'multiple', 'options': ['A', 'B'], 'required': True},
        ]
        res = self.client.post('/api/data/ema/forms/', {'title': 'EMA', 'study_days': [1, 5], 'questions': self.questions}, format='json')
        self.assertEqual(res.status_code, 201, res.data)
        self.form_id = res.data['id']
        self.url = f'/api/data/patients/{self.patient.pk}/ema/'

    def tearDown(self):
        cache.clear()

    def login(self, user):
        self.client.credentials()
        response = self.client.post('/api/auth/login/', {'email': user.email, 'password': 'test-pass-123'}, format='json')
        self.assertEqual(response.status_code, 200, response.data)
        self.client.credentials(HTTP_AUTHORIZATION='Bearer ' + response.data['tokens']['access'])

    def test_nurse_schedule_complete_and_read(self):
        self.login(self.nurse)
        patients = self.client.get('/api/auth/patients/?paginated=true').data['results']
        self.assertEqual(set(patients[0]), {'id', 'name', 'admission_date'})
        self.assertEqual(self.client.get(self.url).data['items'][1]['scheduled_date'].isoformat(), '2026-01-14')
        answers = {'text': 'Well', 'scale': 4, 'single': 'A', 'multi': ['A', 'B']}
        payload = {'form_id': self.form_id, 'day': 5, 'answers': answers}
        self.assertEqual(self.client.post(self.url, payload, format='json').status_code, 201)
        self.assertEqual(self.client.post(self.url, payload, format='json').status_code, 409)
        self.assertEqual(self.client.get(self.url).data['items'][1]['response']['answers'], answers)
        self.assertEqual(self.client.post('/api/data/ema/forms/', {}, format='json').status_code, 403)
        self.assertEqual(self.client.get('/api/data/dashboard/').status_code, 403)
        self.assertEqual(self.client.post(f'/api/auth/patients/{self.patient.id}/', {}, format='json').status_code, 403)

    def test_validation_and_missing_admission(self):
        payload = {'form_id': self.form_id, 'day': 1, 'answers': {'text': 'x', 'scale': 6, 'single': 'A', 'multi': ['A']}}
        self.assertEqual(self.client.post(self.url, payload, format='json').status_code, 400)
        payload['answers']['scale'] = 5
        payload['answers']['multi'] = ['bogus']
        self.assertEqual(self.client.post(self.url, payload, format='json').status_code, 400)
        self.patient.admission_date = None
        self.patient.save()
        self.assertEqual(self.client.post(self.url, payload, format='json').status_code, 400)
        self.assertFalse(EMAResponse.objects.exists())

    def test_staff_provisions_nurse_and_unverified_login_is_blocked(self):
        payload = {'first_name': 'Nurse', 'last_name': 'Sample', 'email': 'new@example.com', 'password': 'StrongPass987!'}
        self.assertEqual(self.client.post('/api/auth/admin/nurses/', payload, format='json').status_code, 403)
        self.doctor.is_staff = True
        self.doctor.save()
        result = self.client.post('/api/auth/admin/nurses/', payload, format='json')
        self.assertEqual(result.status_code, 201, result.data)
        user = User.objects.get(email='new@example.com')
        self.assertEqual(user.role, 'nurse')
        self.assertTrue(user.is_verified)
        self.assertNotIn('password', result.data)
        self.assertEqual(self.client.post('/api/auth/admin/nurses/', payload, format='json').status_code, 400)
