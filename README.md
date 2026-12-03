# Drug Relapse Prevention — Wearable Backend

A Django REST API backend for a drug relapse prevention and monitoring platform. The system follows a **doctor-centric architecture** where doctors are the primary users who manage patients and collect wearable sensor data on their behalf.

## Architecture Overview

```
┌─────────────────────────────────────────────────────────┐
│                     Mobile App (Flutter)                 │
│              (Doctor authenticates & operates)           │
└────────────┬──────────────┬──────────────┬──────────────┘
             │              │              │
      ┌──────▼──────┐ ┌────▼────┐ ┌───────▼───────┐
      │  Auth API   │ │Data API │ │  Chatbot API  │
      │ /api/auth/  │ │/api/data│ │ /api/chatbot/ │
      └──────┬──────┘ └────┬────┘ └───────┬───────┘
             │              │              │
      ┌──────▼──────────────▼──────┐ ┌─────▼──────┐
      │     PostgreSQL (Neon)      │ │  vLLM API  │
      │  Users, Patients, Sensors  │ │ (Llama 70B)│
      └────────────────────────────┘ └────────────┘
```

## Tech Stack

| Layer          | Technology                              |
|----------------|-----------------------------------------|
| Framework      | Django 6.1 + Django REST Framework      |
| Auth           | JWT via `djangorestframework-simplejwt`  |
| Database       | PostgreSQL (Neon serverless)             |
| LLM            | Llama 70B via self-hosted vLLM endpoint |
| Package Mgr    | `uv` (with `pyproject.toml`)            |
| Python         | 3.12+                                   |

## Project Structure

```
backend/
├── backend/              # Django project settings
│   ├── settings.py
│   ├── urls.py           # Root URL routing
│   ├── wsgi.py
│   └── asgi.py
├── users/                # Auth & patient management
│   ├── models.py         # User (Doctor), Patient, PasswordResetOTP
│   ├── serializers.py
│   ├── views.py
│   ├── urls.py
│   └── tests.py
├── data/                 # Wearable sensor data collection
│   ├── models.py         # DataCollectionDay, SensorReading (35 sensor fields)
│   ├── serializers.py
│   ├── views.py
│   ├── urls.py
│   └── tests.py
├── chatbot/              # AI wellness assistant
│   ├── models.py         # Conversation, Message
│   ├── nvidia_client.py  # vLLM client wrapper
│   ├── serializers.py
│   ├── views.py
│   └── urls.py
├── manage.py
├── pyproject.toml
└── .env                  # Environment variables (not committed)
```

## Quick Start

### Prerequisites

- Python 3.12+
- [`uv`](https://docs.astral.sh/uv/) package manager
- PostgreSQL database (or Neon account)

### Setup

```bash
# Clone and navigate
cd backend/

# Install dependencies
uv sync

# Configure environment variables
cp .env.example .env
# Edit .env with your DATABASE_URL and LLM credentials

# Run migrations
uv run python manage.py migrate

# Start development server
uv run python manage.py runserver
```

### Environment Variables

| Variable        | Description                          | Example                                |
|-----------------|--------------------------------------|----------------------------------------|
| `DATABASE_URL`  | PostgreSQL connection string         | `postgresql://user:pass@host/dbname`   |
| `LLM_BASE_URL`  | vLLM-compatible endpoint URL         | `https://your-vllm-host/llm/v1`       |
| `LLM_MODEL_NAME`| Model name on the vLLM server        | `llama70b`                             |
| `LLM_API_KEY`   | API key for the LLM endpoint         | `not-needed` (for self-hosted)         |

### Running Tests

```bash
uv run python manage.py test users data -v 2
```

## Data Model

```
┌──────────┐       M:N        ┌───────────┐
│   User   │◄────────────────►│  Patient   │
│ (Doctor) │   doctors M2M    │            │
└──────────┘                  └─────┬──────┘
     │                              │ 1:N
     │                        ┌─────▼──────────────┐
     │                        │ DataCollectionDay   │
     │                        │ (patient + date)    │
     │                        └─────┬──────────────┘
     │                              │ 1:N
     │                        ┌─────▼──────────────┐
     │                        │   SensorReading     │
     │                        │  (35 sensor fields) │
     │                        └────────────────────┘
     │
     │ 1:N                    1:N
     ├───────────────► Conversation ──────► Message
     │
     └───────────────► PasswordResetOTP
```

## API Documentation

See **[API_CONTRACTS.md](./API_CONTRACTS.md)** for the full API reference with request/response schemas for every endpoint.

## Key Design Decisions

- **Doctor-centric**: Only doctors register and authenticate. Patients are non-auth data records managed by their doctors.
- **Many-to-many**: A patient can be shared across multiple doctors for collaborative care.
- **Soft-delete**: Patients are never hard-deleted — `DELETE` sets `is_active=False` to preserve data integrity.
- **Idempotent syncs**: Collection days use `get_or_create`, sensor uploads use `ignore_conflicts` — safe to re-sync.
- **JWT auth**: 7-day access tokens, 30-day refresh tokens with rotation.

### ADARP historical research replay

This feature is isolated from clinical patient records. The local demo holds one
preselected 330-second window per participant (P102, P106, P108, P111, P112).
“Load recording” reads the historical BVP, EDA, temperature and IBI streams
from the extracted ADARP files, validates them, and stores the original samples
in the research database. Loading the same window again replaces its samples.
For the isolated local demo, loading a recording also creates or reuses a
clearly labeled research example in Patients. Its Collection days and Sensor
records tabs show the original E4 streams, paginated by sensor. These historical
samples are not Nudge readings, do not enter clinical averages or review counts,
and are not included in the clinical CSV export. Automatic creation is enabled
only by `ADARP_CREATE_DEMO_PATIENTS` in local demo settings.

“Run prediction” reads those stored samples, recomputes 42 features and passes
the matching 15 selected features to the general TorchScript stress model. The
server reports measured reading/validation, storage, extraction, model loading,
and inference times. Model loading is cached after the first request.

These are historical readings, not a live sensor stream; the feature window
includes 30 seconds after its center. Data may overlap model training. The model
produces a stress score, not a validated probability of relapse or a clinical
assessment. The survey and outcome labels are never used as inference inputs.
The paired general `.joblib` file supplies the feature manifest and scaler
verification; it is not the participant-specific `.joblib` used by the former
demo. Only load model files from trusted sources.

Install project dependencies, including scikit-learn 1.7.2 and PyTorch. Keep
`ema_stress_model.pt` and `ema_stress_model.joblib` in `../model_demo/` or set
`ADARP_MODEL_DIR`. Extract the ADARP sensor dataset beneath
`../model_demo/extracted/Sensor Data/Part 102C/` and the corresponding folders.
Apply migrations and create the participant window index once:

```sh
python manage.py migrate
python manage.py import_adarp_demo ../model_demo/extracted
```

For the isolated local research database, use
`--settings=backend.adarp_local_settings` with these commands. On this
workstation launch `./dashboard/scripts/start-adarp-demo.sh`, then open
http://127.0.0.1:5176. The local demonstration account is
`demo.clinician@example.test` / `NudgeTest2026!`. It only accesses the local
demo database. Never expose the local settings or demo credentials publicly.

Source: Sah et al., ADARP dataset, Zenodo DOI 10.5281/zenodo.6640290 (CC BY 4.0).
