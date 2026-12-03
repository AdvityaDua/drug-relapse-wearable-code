"""Historical ADARP replay, isolated from patient records and clinical use."""
from functools import lru_cache
from pathlib import Path
from time import perf_counter
import logging

from django.conf import settings
from django.db import transaction
from users.models import Patient
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from .models import ADARPDemoWindow

logger = logging.getLogger(__name__)
PARTICIPANTS = (102, 106, 108, 111, 112)


def get_window(request):
    participant = request.data.get('participant_id')
    if type(participant) is not int or participant not in PARTICIPANTS:
        return None, Response({'detail': 'Select an available research participant.'}, status=400)
    window = ADARPDemoWindow.objects.filter(participant_id=participant).order_by('center_epoch').first()
    if not window:
        return None, Response({'detail': 'No recording is available for this participant.'}, status=404)
    return window, None


def model_root():
    return Path(getattr(settings, 'ADARP_MODEL_DIR', settings.BASE_DIR.parent / 'model_demo'))


@lru_cache(maxsize=1)
def load_general_model():
    import joblib
    import numpy as np
    import sklearn
    import torch
    if sklearn.__version__ != '1.7.2':
        raise ValueError('General model requires scikit-learn 1.7.2')
    artifact = joblib.load(model_root() / 'ema_stress_model.joblib')
    manifest = artifact['selected_features']
    if len(manifest) != 15 or len(set(manifest)) != 15:
        raise ValueError('Invalid 15-feature manifest')
    pipeline = artifact['pipeline']
    idx = pipeline.named_steps['selectkbest'].get_support(indices=True)
    if [artifact['feature_columns'][i] for i in idx] != manifest:
        raise ValueError('Feature manifest mismatch')
    # The TorchScript model is trusted only after verifying its saved scaler.
    model = torch.jit.load(str(model_root() / 'ema_stress_model.pt'), map_location='cpu')
    model.eval()
    scaler = pipeline.named_steps['standardscaler']
    if not (np.allclose(model.mean.numpy(), scaler.mean_[idx]) and np.allclose(model.scale.numpy(), scaler.scale_[idx])):
        raise ValueError('TorchScript scaler does not match the feature manifest')
    torch.set_num_threads(1)
    return model, manifest


def attach_demo_patient(window):
    """Create a labeled example only when explicitly enabled in local demo settings."""
    if not getattr(settings, 'ADARP_CREATE_DEMO_PATIENTS', False):
        return window
    with transaction.atomic():
        window = ADARPDemoWindow.objects.select_for_update().get(pk=window.pk)
        if window.demo_patient_id is None:
            patient = Patient.objects.create(
                name=f'ADARP P{window.participant_id} · Research example',
                device_id=f'ADARP-E4-P{window.participant_id}',
                notes='Historical public ADARP dataset recording. Research demonstration only; not a clinical patient.',
            )
            window.demo_patient = patient
            window.save(update_fields=['demo_patient'])
    return window


def summary(window):
    raw = window.raw_signals
    counts = {key: len(raw[key]['values']) for key in ('bvp', 'eda', 'tmp', 'ibi')}
    preview = {key: raw[key]['values'][:5] for key in ('bvp', 'eda', 'tmp')}
    preview['ibi'] = [value for _, value in raw['ibi']['values'][:5]]
    rates = {key: raw[key]['rate_hz'] for key in ('bvp', 'eda', 'tmp')}
    return {'participant_id': window.participant_id, 'window_center_epoch': window.center_epoch,
            'duration_seconds': 330, 'demo_patient_id': window.demo_patient_id, 'sample_counts': counts, 'sample_rates_hz': rates, 'preview': preview}


class ADARPDemo(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        if request.user.role != 'doctor':
            return Response({'detail': 'Doctor access required.'}, status=403)
        return Response({'participants': list(ADARPDemoWindow.objects.values('participant_id').distinct().order_by('participant_id'))})

    def post(self, request):
        if request.user.role != 'doctor':
            return Response({'detail': 'Doctor access required.'}, status=403)
        window, error = get_window(request)
        if error:
            return error
        if not window.raw_signals:
            return Response({'detail': 'Load and store the recording before running a prediction.'}, status=409)
        try:
            from .adarp_features import extract_from_raw
            import torch
            start = perf_counter()
            features = extract_from_raw(window.raw_signals)
            feature_ms = (perf_counter() - start) * 1000
            start = perf_counter()
            model, manifest = load_general_model()
            model_load_ms = (perf_counter() - start) * 1000
            tensor = torch.tensor([[features[name] for name in manifest]], dtype=torch.float64)
            start = perf_counter()
            with torch.inference_mode():
                score = float(model(tensor).reshape(-1)[0])
            inference_ms = (perf_counter() - start) * 1000
            if not 0 <= score <= 1:
                raise ValueError('Invalid model output')
        except Exception:
            logger.exception('ADARP demo inference failed for participant %s', window.participant_id)
            return Response({'detail': 'Prediction could not run. Check the stored recording and model dependencies.'}, status=503)
        return Response({'participant_id': window.participant_id, 'window_center_epoch': window.center_epoch,
                         'prediction': int(score >= 0.5), 'stress_score': score,
                         'model': 'General TorchScript stress model', 'features_computed': len(features),
                         'features_used': len(manifest), 'feature_ms': round(feature_ms, 2),
                         'model_load_ms': round(model_load_ms, 2), 'inference_ms': round(inference_ms, 2),
                         'notice': 'Historical research replay; not a relapse prediction or clinical assessment.'})


class ADARPImport(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        if request.user.role != 'doctor':
            return Response({'detail': 'Doctor access required.'}, status=403)
        window, error = get_window(request)
        if error:
            return error
        try:
            from .adarp_features import find_recording, read_raw, extract_from_raw
            root = Path(getattr(settings, 'ADARP_SENSOR_ROOT', model_root() / 'extracted'))
            start = perf_counter()
            session, center = find_recording(root, window.participant_id, window.center_epoch)
            raw = read_raw(session, center)
            # Validate before writing; no survey labels are added to inference data.
            extract_from_raw(raw)
            read_ms = (perf_counter() - start) * 1000
            start = perf_counter()
            window.raw_signals = raw
            window.save(update_fields=['raw_signals'])
            window = attach_demo_patient(window)
            store_ms = (perf_counter() - start) * 1000
        except Exception:
            logger.exception('ADARP raw recording import failed for participant %s', window.participant_id)
            return Response({'detail': 'Could not load this recording. Check the extracted dataset files.'}, status=503)
        return Response({**summary(window), 'read_ms': round(read_ms, 2), 'store_ms': round(store_ms, 2)})


class ADARPPatientRecording(APIView):
    """Expose historical streams only for explicitly linked research examples."""
    permission_classes = [IsAuthenticated]

    def get(self, request, patient_id):
        if request.user.role != 'doctor':
            return Response({'detail': 'Doctor access required.'}, status=403)
        patient = Patient.objects.filter(pk=patient_id, is_active=True).first()
        if not patient:
            return Response({'detail': 'Patient not found.'}, status=404)
        window = ADARPDemoWindow.objects.filter(demo_patient_id=patient_id, raw_signals__isnull=False).first()
        if not window or not window.raw_signals:
            return Response({'recording': None})
        stream = request.query_params.get('stream', 'bvp')
        if stream not in ('bvp', 'eda', 'tmp', 'ibi'):
            return Response({'detail': 'Invalid sensor stream.'}, status=400)
        try:
            offset = int(request.query_params.get('offset', '0'))
            if offset < 0:
                raise ValueError
        except ValueError:
            return Response({'detail': 'Invalid offset.'}, status=400)
        raw = window.raw_signals[stream]
        values = raw['values']
        end = min(offset + 50, len(values))
        if stream == 'ibi':
            rows = [{'index': i, 'offset_seconds': round(values[i][0] - (window.center_epoch - 300), 3), 'value': values[i][1]} for i in range(offset, end)]
        else:
            rate = raw['rate_hz']
            rows = [{'index': i, 'offset_seconds': round(i / rate, 4), 'value': values[i]} for i in range(offset, end)]
        return Response({'recording': {**summary(window), 'stream': stream, 'total': len(values),
                                      'offset': offset, 'next_offset': end if end < len(values) else None,
                                      'previous_offset': max(0, offset - 50) if offset else None, 'rows': rows}})
