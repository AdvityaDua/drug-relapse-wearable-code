import json
from pathlib import Path
from django.core.management.base import BaseCommand, CommandError
from django.core.exceptions import ValidationError
from django.db import transaction
from data.models import EMAQuestionnaire
from users.models import Patient

class Command(BaseCommand):
    help = 'Create an approved EMA questionnaire version and assign it to patients.'
    def add_arguments(self, parser):
        parser.add_argument('definition', help='Path to JSON containing title, version and questions.')
        parser.add_argument('--patient-id', type=int, action='append', required=True)
    def handle(self, *args, **options):
        try:
            definition = json.loads(Path(options['definition']).read_text(encoding='utf-8'))
            questionnaire = EMAQuestionnaire(title=definition['title'], version=definition['version'], questions=definition['questions'], is_active=True)
            questionnaire.full_clean()
        except (OSError, ValueError, KeyError, TypeError, ValidationError) as exc:
            raise CommandError(f'Invalid questionnaire: {exc}') from exc
        ids = set(options['patient_id'])
        patients = list(Patient.objects.filter(id__in=ids, is_active=True))
        if len(patients) != len(ids): raise CommandError('One or more patient IDs do not exist or are inactive.')
        with transaction.atomic():
            questionnaire.save()
            questionnaire.patients.set(patients)
        self.stdout.write(self.style.SUCCESS(f'Created questionnaire {questionnaire.pk} and assigned it to {len(patients)} patient(s).'))
