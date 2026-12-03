from django.test import TestCase
from django.contrib.auth import get_user_model
from rest_framework.test import APIClient
from users.models import Patient
from .models import EMAQuestionnaire, EMASubmission

class EMATests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.user = get_user_model().objects.create_user(username='ema', email='ema@example.com', password='pass')
        self.patient = Patient.objects.create(name='Test')
        self.other = Patient.objects.create(name='Other')
        self.questionnaire = EMAQuestionnaire.objects.create(title='Test form', version='1', is_active=True, questions=[
            {'id':'mood','label':'Mood','type':'single_choice','required':True,'options':[{'value':'a','label':'A'},{'value':'b','label':'B'}]},
            {'id':'note','label':'Note','type':'text','required':False},
        ])
        self.questionnaire.patients.add(self.patient)
        self.payload = {'submission_id':'de69969b-5f9a-4a46-88d7-59a212dbc472', 'questionnaire_id':self.questionnaire.id, 'completed_at':'2026-12-03T12:00:00Z', 'answers':{'mood':'a'}}
        self.url = f'/api/data/patients/{self.patient.id}/ema/submissions/'

    def test_auth_and_patient_assignment(self):
        self.assertEqual(self.client.get(f'/api/data/patients/{self.patient.id}/ema/questionnaires/').status_code, 401)
        self.client.force_authenticate(self.user)
        first = self.client.get(f'/api/data/patients/{self.patient.id}/ema/questionnaires/').data
        second = self.client.get(f'/api/data/patients/{self.other.id}/ema/questionnaires/').data
        self.assertIn(self.questionnaire.id, [item['id'] for item in first])
        self.assertNotIn(self.questionnaire.id, [item['id'] for item in second])
        self.assertEqual(len(next(item for item in second if item['title'] == 'Weekly Patient Self-Report')['questions']), 15)
        self.assertEqual(self.client.post(f'/api/data/patients/{self.other.id}/ema/submissions/', self.payload, format='json').status_code, 404)

    def test_validate_store_retry_and_conflict(self):
        self.client.force_authenticate(self.user)
        invalid = {**self.payload, 'answers': {}}
        self.assertEqual(self.client.post(self.url, invalid, format='json').status_code, 400)
        invalid['answers'] = {'mood':'invalid'}
        self.assertEqual(self.client.post(self.url, invalid, format='json').status_code, 400)
        first = self.client.post(self.url, self.payload, format='json')
        self.assertEqual(first.status_code, 201)
        retry = self.client.post(self.url, self.payload, format='json')
        self.assertEqual(retry.status_code, 200)
        self.assertTrue(retry.data['replayed'])
        self.assertEqual(EMASubmission.objects.count(), 1)
        record = EMASubmission.objects.get()
        self.assertEqual(record.patient, self.patient)
        self.assertEqual(record.recorded_by, self.user)
        self.assertEqual(record.answers, {'mood':'a'})
        self.assertEqual(self.client.post(self.url, {**self.payload, 'answers':{'mood':'b'}}, format='json').status_code, 409)

    def test_default_available_to_new_patients_and_saved(self):
        self.client.force_authenticate(self.user)
        new_patient = Patient.objects.create(name='New patient')
        listing = self.client.get(f'/api/data/patients/{new_patient.id}/ema/questionnaires/').data
        questionnaire = next(item for item in listing if item['title'] == 'Weekly Patient Self-Report')
        payload = {**self.payload, 'questionnaire_id': questionnaire['id'], 'answers': {'q1': 4}}
        response = self.client.post(f'/api/data/patients/{new_patient.id}/ema/submissions/', payload, format='json')
        self.assertEqual(response.status_code, 201)
        self.assertEqual(EMASubmission.objects.get().answers, {'q1': 4})
