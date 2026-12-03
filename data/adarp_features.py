"""Offline ADARP feature extraction for the research demo.

The feature formulas and 330-second window match Sensor/correct_pipeline.py.
Windows are historical recordings, not prospective predictions.
"""
import math
from pathlib import Path
import numpy as np
from scipy import signal, stats

PARTICIPANTS = (102, 106, 108, 111, 112)


def _regular(path, center):
    with path.open() as f:
        start, rate = float(f.readline()), float(f.readline())
        first = max(0, int((center - 300 - start) * rate))
        last = int((center + 30 - start) * rate) + 1
        if last <= first:
            return np.array([]), rate
        # Read just the window, never the full E4 stream into memory.
        import itertools
        vals = np.fromiter((float(line) for line in itertools.islice(f, first, last)), dtype=float)
        return vals, rate


def _stats(w):
    if len(w) < 10:
        return {}
    return dict(mean=np.mean(w), std=np.std(w), min=np.min(w), max=np.max(w),
                range=np.ptp(w), median=np.median(w), iqr=stats.iqr(w),
                skewness=stats.skew(w), kurtosis=stats.kurtosis(w),
                energy=np.mean(w ** 2), slope=stats.linregress(np.arange(len(w)), w).slope,
                p25=np.percentile(w, 25), p75=np.percentile(w, 75), p90=np.percentile(w, 90))


def read_raw(session, center):
    """Read the historical E4 window as independent streams with original rates."""
    session = Path(session)
    raw = {}
    for filename, key in [('BVP.csv', 'bvp'), ('TEMP.csv', 'tmp'), ('EDA.csv', 'eda')]:
        samples, rate = _regular(session / filename, center)
        if not np.isfinite(samples).all() or len(samples) < rate * 320:
            raise ValueError(f'Incomplete {key} data')
        raw[key] = {'rate_hz': rate, 'values': samples.tolist()}
    with (session / 'IBI.csv').open() as f:
        start = float(f.readline().split(',')[0])
        intervals = []
        for row in f:
            parts = row.strip().split(',')
            if len(parts) == 2:
                offset, value = map(float, parts)
                if center - 300 <= start + offset <= center + 30:
                    intervals.append([start + offset, value])
    if len(intervals) < 5 or not np.isfinite(intervals).all():
        raise ValueError('Incomplete IBI data')
    raw['ibi'] = {'values': intervals}
    return raw


def extract_from_raw(raw):
    """Compute the same 42 features from stored E4 samples, not cached features."""
    features = {}
    for prefix in ('bvp', 'tmp'):
        w = np.asarray(raw[prefix]['values'], dtype=float)
        rate = float(raw[prefix]['rate_hz'])
        if rate <= 0 or len(w) < rate * 320 or not np.isfinite(w).all():
            raise ValueError(f'Incomplete {prefix} data')
        features.update({f'{prefix}_{k}': v for k, v in _stats(w).items()})
    w = np.asarray(raw['eda']['values'], dtype=float)
    rate = float(raw['eda']['rate_hz'])
    if rate < 2 or len(w) < rate * 320 or not np.isfinite(w).all():
        raise ValueError('Incomplete EDA data')
    b, a = signal.butter(2, 0.05 / (rate / 2), btype='low')
    scl = signal.filtfilt(b, a, w)
    scr = w - scl
    eda = dict(eda_mean=np.mean(w), eda_std=np.std(w), eda_range=np.ptp(w),
               eda_slope=stats.linregress(np.arange(len(w)), w).slope,
               scl_mean=np.mean(scl), scl_std=np.std(scl), scr_mean=np.mean(scr),
               scr_std=np.std(scr), scr_peaks=len(signal.find_peaks(scr, height=0.01)[0]))
    features.update({f'eda_{k}': v for k, v in eda.items()})
    rr = np.asarray([v[1] for v in raw['ibi']['values']], dtype=float) * 1000
    if len(rr) < 5 or not np.isfinite(rr).all():
        raise ValueError('Incomplete IBI data')
    delta = np.diff(rr)
    hrv = dict(hrv_mean_rr=np.mean(rr), hrv_sdnn=np.std(rr),
               hrv_rmssd=np.sqrt(np.mean(delta ** 2)),
               hrv_pnn50=np.sum(np.abs(delta) > 50) / len(delta),
               hrv_mean_hr=60000 / np.mean(rr) if np.mean(rr) > 0 else 0)
    features.update({f'hrv_{k}': v for k, v in hrv.items()})
    if any(not math.isfinite(float(v)) for v in features.values()):
        raise ValueError('Non-finite features')
    return {k: float(v) for k, v in features.items()}


def extract(session, center):
    try:
        return extract_from_raw(read_raw(session, center))
    except ValueError:
        return None


def find_recording(root, participant, center):
    """Locate a preselected demo window within the configured dataset directory."""
    base = Path(root) / 'Sensor Data' / f'Part {participant}C'
    for session in sorted(base.iterdir()):
        if not all((session / name).is_file() for name in ('BVP.csv', 'EDA.csv', 'TEMP.csv', 'IBI.csv')):
            continue
        with (session / 'BVP.csv').open() as f:
            start = float(f.readline())
        for offset in (600, 1200, 1800):
            if int(start + offset) == center:
                return session, start + offset
    raise FileNotFoundError('The original recording is not available for this participant')


def first_valid_window(root, participant):
    base = Path(root) / 'Sensor Data' / f'Part {participant}C'
    for session in sorted(base.iterdir()):
        if not all((session / name).is_file() for name in ('BVP.csv', 'EDA.csv', 'TEMP.csv', 'IBI.csv')):
            continue
        with (session / 'BVP.csv').open() as f:
            start = float(f.readline())
        for offset in (600, 1200, 1800):
            try:
                features = extract(session, start + offset)
                if features:
                    return int(start + offset), features
            except (ValueError, OSError, ZeroDivisionError):
                continue
    return None
