from pathlib import Path
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from data.adarp_features import PARTICIPANTS, first_valid_window
from data.models import ADARPDemoWindow


class Command(BaseCommand):
    help = 'Import one quality-checked historical sensor window per ADARP participant.'

    def add_arguments(self, parser):
        parser.add_argument('sensor_root', type=Path, help='Folder containing Sensor Data/Part ...')

    def handle(self, *args, **options):
        root = options['sensor_root']
        results = []
        for participant in PARTICIPANTS:
            try:
                window = first_valid_window(root, participant)
            except OSError as exc:
                raise CommandError(f'Cannot read participant {participant}: {exc}') from exc
            if not window:
                raise CommandError(f'No complete signal window for participant {participant}; no data imported.')
            results.append((participant, *window))
        with transaction.atomic():
            for participant, center, features in results:
                _, created = ADARPDemoWindow.objects.update_or_create(
                    participant_id=participant, center_epoch=center, defaults={'features': features})
                self.stdout.write(f'P{participant}: {"created" if created else "updated"}')
