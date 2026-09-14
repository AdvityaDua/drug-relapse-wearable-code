# Drug Relapse Prevention — Backend Codebase Reference

> **Framework:** Django 6.1 + Django REST Framework  
> **Auth Engine:** JWT via `djangorestframework-simplejwt` (7-day access, 30-day refresh)  
> **Database:** PostgreSQL (Neon serverless connection)  
> **LLM Engine:** vLLM-hosted OpenAI-compatible endpoint (`llama70b`)  
> **Architecture Pattern:** Doctor-centric, Patient-management, Sensor Data Ingestion & Wellness Assistant  
> **Document Generated:** September 10, 2026

---

## 1. Directory & File Reference Map

Below is a complete index of all source files in the `backend/` directory:

```
backend/
├── manage.py                      # Django CLI management script
├── pyproject.toml                 # Dependencies & Python 3.12+ project definition
├── API_CONTRACTS.md               # End-to-end API specification with request/response examples
├── README.md                      # Backend project summary & setup instructions
├── backend/                       # Core Django Project Module
│   ├── __init__.py
│   ├── settings.py                # Database configuration, SimpleJWT, CORS, Installed Apps
│   ├── urls.py                    # Root URL router mapping /api/auth/, /api/data/, /api/chatbot/
│   ├── wsgi.py                    # WSGI gateway entry point
│   └── asgi.py                    # ASGI async gateway entry point
├── users/                         # Authentication & Patient Management App
│   ├── __init__.py
│   ├── admin.py
│   ├── apps.py                    # Users app config
│   ├── models.py                  # User (Doctor), Patient (M2M Doctors), PasswordResetOTP
│   ├── serializers.py             # Auth & Patient CRUD serializers with password validators
│   ├── views.py                   # Register, Login, Profile, PatientListCreate, PatientDetail, OTP views
│   ├── urls.py                    # /api/auth/* endpoint routing
│   └── tests.py                   # Auth & Patient management unit test suite
├── data/                          # Sensor Data Collection & Bulk Ingestion App
│   ├── __init__.py
│   ├── admin.py
│   ├── apps.py                    # Data app config
│   ├── models.py                  # DataCollectionDay (unique per patient/date), SensorReading (35 fields)
│   ├── serializers.py             # Collection day & bulk sensor upload serializers (with ignore_conflicts)
│   ├── views.py                   # Day creation, bulk upload, timestamped sync, latest reading views
│   ├── urls.py                    # /api/data/* endpoint routing
│   └── tests.py                   # Data ingestion & idempotency unit test suite
└── chatbot/                       # AI Health & Wellness Assistant App
    ├── __init__.py
    ├── admin.py
    ├── apps.py                    # Chatbot app config
    ├── models.py                  # Conversation, Message (system/user/assistant roles)
    ├── nvidia_client.py           # vLLM client wrapper (OpenAI client format) with System Prompt
    ├── serializers.py             # Conversation list/detail & chat request serializers
    ├── views.py                   # ChatView, ConversationListView, ConversationDetailView
    └── urls.py                    # /api/chatbot/* endpoint routing
```

---

## 2. System Architecture & Relational Data Model

### Relational Schema Diagram

```
┌─────────────────────────┐           M:N Shared Care          ┌─────────────────────────┐
│       users.User        │◄──────────────────────────────────►│      users.Patient      │
│  (Custom AbstractUser)  │   doctors (ManyToMany field)       │ (Managed by Doctors)    │
│  - email (unique)       │                                    │  - name, dob, gender    │
│  - role: 'doctor'       │                                    │  - device_id            │
│  - is_verified: bool    │                                    │  - substance_type       │
└───────────┬─────────────┘                                    │  - is_active (soft-del) │
            │                                                  └────────────┬────────────┘
            │                                                               │
            ├─────────────────┐ 1:N                                         │ 1:N
            │                 ▼                                             ▼
            │     ┌────────────────────────┐                   ┌─────────────────────────┐
            │     │ users.PasswordResetOTP │                   │data.DataCollectionDay   │
            │     │  - code (6-digit)      │                   │  - date (YYYY-MM-DD)    │
            │     │  - is_used: bool       │                   │  - device_id            │
            │     └────────────────────────┘                   │  - Unique(patient, date)│
            │                                                  └────────────┬────────────┘
            │ 1:N                                                           │
            ▼                                                               │ 1:N
┌──────────────────────────┐                                                ▼
│   chatbot.Conversation   │                                   ┌─────────────────────────┐
│  - title                 │                                   │   data.SensorReading    │
│  - updated_at            │                                   │  - time (Unix Epoch)    │
└───────────┬──────────────┘                                   │  - 35 Sensor Fields     │
            │ 1:N                                              │  - Unique(day, time)    │
            ▼                                                  └─────────────────────────┘
┌──────────────────────────┐
│     chatbot.Message      │
│  - role: system/user/asst│
│  - content               │
└──────────────────────────┘
```

---

## 3. Comprehensive Endpoints & URL Route Index

All endpoints are prefixed with the root base URL (e.g. `http://localhost:8000`).

### Authentication & Patient Management (`/api/auth/`)
Configured in [`users/urls.py`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/urls.py).

| Endpoint | Method | Permission | Description | Handler View Class |
| :--- | :---: | :---: | :--- | :--- |
| `/api/auth/register/` | `POST` | 🔓 Public | Doctor account registration; returns user object & JWT pair. | [`RegisterView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L34) |
| `/api/auth/login/` | `POST` | 🔓 Public | Doctor login with email & password; returns JWT access/refresh. | [`LoginView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L75) |
| `/api/auth/profile/` | `GET`, `PUT` | 🔒 JWT Auth | Retrieve or partially update the authenticated doctor's profile. | [`ProfileView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L113) |
| `/api/auth/token/refresh/` | `POST` | 🔓 Public | SimpleJWT token refresh; exchanges refresh token for new access token. | [`TokenRefreshView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L411) |
| `/api/auth/forgot-password/` | `POST` | 🔓 Public | Triggers 6-digit OTP code email generation (10-minute expiry). | [`ForgotPasswordView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L246) |
| `/api/auth/verify-otp/` | `POST` | 🔓 Public | Validates OTP code before presenting password reset form. | [`VerifyOTPView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L301) |
| `/api/auth/reset-password/` | `POST` | 🔓 Public | Resets doctor account password using a valid OTP code. | [`ResetPasswordView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L349) |
| `/api/auth/patients/` | `GET`, `POST` | 🔒 JWT Auth | List active patients for doctor (or `?include_inactive=true`); create patient. | [`PatientListCreateView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L138) |
| `/api/auth/patients/<id>/` | `GET`, `PUT`, `DELETE` | 🔒 JWT Auth | Retrieve, update, or soft-delete (`is_active=False`) a patient. | [`PatientDetailView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/users/views.py#L188) |

### Wearable Sensor Data Management (`/api/data/`)
Configured in [`data/urls.py`](file:///Users/yowansharma/Capstone%20Redesigned/backend/data/urls.py).

| Endpoint | Method | Permission | Description | Handler View Class |
| :--- | :---: | :---: | :--- | :--- |
| `/api/data/patients/<p_id>/days/` | `POST`, `GET` | 🔒 JWT Auth | `POST` creates/gets collection day (`get_or_create`). `GET` lists days with `reading_count`. | [`DataCollectionDayView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/data/views.py#L29) |
| `/api/data/patients/<p_id>/days/<id>/` | `GET` | 🔒 JWT Auth | Gets collection day details including `first_reading_time` and `last_reading_time`. | [`DataCollectionDayDetailView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/data/views.py#L108) |
| `/api/data/patients/<p_id>/upload/` | `POST` | 🔒 JWT Auth | Idempotent bulk sensor reading upload (max 1000 per request, uses `ignore_conflicts`). | [`SensorUploadView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/data/views.py#L166) |
| `/api/data/patients/<p_id>/sync/` | `GET` | 🔒 JWT Auth | Paginated timestamp sync (`?after=<epoch>`) for incremental mobile catch-up. | [`SensorSyncView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/data/views.py#L227) |
| `/api/data/patients/<p_id>/latest/` | `GET` | 🔒 JWT Auth | Quick-glance fetch of the single most recent sensor reading for dashboard UI. | [`SensorLatestView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/data/views.py#L275) |

### AI Chatbot Assistant (`/api/chatbot/`)
Configured in [`chatbot/urls.py`](file:///Users/yowansharma/Capstone%20Redesigned/backend/chatbot/urls.py).

| Endpoint | Method | Permission | Description | Handler View Class |
| :--- | :---: | :---: | :--- | :--- |
| `/api/chatbot/chat/` | `POST` | 🔒 JWT Auth | Sends user query to vLLM (`llama70b`), persists conversation & message history. | [`ChatView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/chatbot/views.py#L22) |
| `/api/chatbot/conversations/` | `GET` | 🔒 JWT Auth | List all past conversations with annotated `message_count`. | [`ConversationListView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/chatbot/views.py#L116) |
| `/api/chatbot/conversations/<id>/` | `GET`, `DELETE` | 🔒 JWT Auth | Retrieve complete thread message history or delete conversation. | [`ConversationDetailView`](file:///Users/yowansharma/Capstone%20Redesigned/backend/chatbot/views.py#L144) |

---

## 4. Sensor Model Field Reference (35 Data Fields)

Defined in [`data/models.py`](file:///Users/yowansharma/Capstone%20Redesigned/backend/data/models.py#L45).

```python
class SensorReading(models.Model):
    collection_day = ForeignKey(DataCollectionDay, on_delete=CASCADE, related_name='readings')
    time = PositiveBigIntegerField()  # Unix epoch seconds

    # Biometrics & Optics
    gsr = SmallIntegerField(null=True, blank=True)         # TLA2022 raw ADC
    bodyTemp = FloatField(null=True, blank=True)           # MAX30205 body temp °C
    hr = IntegerField(null=True, blank=True)               # MAX30102 Heart Rate (bpm)
    validHR = SmallIntegerField(null=True, blank=True)     # HR validity flag (1/0)
    spo2 = IntegerField(null=True, blank=True)             # MAX30102 SpO2 %
    validSPO2 = SmallIntegerField(null=True, blank=True)   # SpO2 validity flag (1/0)

    # Orientation (BNO055)
    bno055_euler_heading = FloatField(null=True, blank=True) # Heading (yaw) °
    bno055_euler_roll = FloatField(null=True, blank=True)    # Roll °
    bno055_euler_pitch = FloatField(null=True, blank=True)   # Pitch °
    bno055_quat_w = FloatField(null=True, blank=True)        # Quaternion W
    bno055_quat_x = FloatField(null=True, blank=True)        # Quaternion X
    bno055_quat_y = FloatField(null=True, blank=True)        # Quaternion Y
    bno055_quat_z = FloatField(null=True, blank=True)        # Quaternion Z

    # Motion Vectors (m/s² & dps & µT)
    bno055_linear_x = FloatField(null=True, blank=True)     # Linear accel X (no gravity)
    bno055_linear_y = FloatField(null=True, blank=True)     # Linear accel Y (no gravity)
    bno055_linear_z = FloatField(null=True, blank=True)     # Linear accel Z (no gravity)
    bno055_gravity_x = FloatField(null=True, blank=True)    # Gravity vector X
    bno055_gravity_y = FloatField(null=True, blank=True)    # Gravity vector Y
    bno055_gravity_z = FloatField(null=True, blank=True)    # Gravity vector Z
    bno055_accel_x = FloatField(null=True, blank=True)      # Raw accel X
    bno055_accel_y = FloatField(null=True, blank=True)      # Raw accel Y
    bno055_accel_z = FloatField(null=True, blank=True)      # Raw accel Z
    bno055_gyro_x = FloatField(null=True, blank=True)       # Angular velocity X (dps)
    bno055_gyro_y = FloatField(null=True, blank=True)       # Angular velocity Y (dps)
    bno055_gyro_z = FloatField(null=True, blank=True)       # Angular velocity Z (dps)
    bno055_mag_x = FloatField(null=True, blank=True)        # Magnetic field X (µT)
    bno055_mag_y = FloatField(null=True, blank=True)        # Magnetic field Y (µT)
    bno055_mag_z = FloatField(null=True, blank=True)        # Magnetic field Z (µT)

    # Status & Calibration
    bno055_temp = SmallIntegerField(null=True, blank=True)  # IMU chip temperature °C
    bno055_calib_sys = SmallIntegerField(null=True, blank=True)
    bno055_calib_gyro = SmallIntegerField(null=True, blank=True)
    bno055_calib_accel = SmallIntegerField(null=True, blank=True)
    bno055_calib_mag = SmallIntegerField(null=True, blank=True)

    synced_at = DateTimeField(auto_now_add=True)
```

---

## 5. AI Chatbot Integration Architecture

Implemented in [`chatbot/nvidia_client.py`](file:///Users/yowansharma/Capstone%20Redesigned/backend/chatbot/nvidia_client.py).

- **Client Wrapper:** Leverages standard `openai.OpenAI` SDK configured for a self-hosted `vLLM` proxy endpoint.
- **Model:** `llama70b` (specified via `LLM_MODEL_NAME`).
- **Generation Parameters:** `temperature=0.6`, `top_p=0.8`, `max_tokens=1024`.
- **System Prompt Rules:**
  1. Empathic, compassionate tone for relapse prevention support.
  2. Strict prohibition against hallucinating biometric data if none has been synced.
  3. No medical diagnosis or prescription advice allowed.
  4. Clear acknowledgement when information is missing or uncertain.

---

## 6. Key Implementation Decisions

1. **Doctor-Centric Ownership:** Patients do not log in. Every patient record is associated via ManyToMany (`doctors`) to authorized doctor user accounts.
2. **Soft Deletion Safety:** Patients are hidden via `is_active=False` upon deletion to maintain audit trails and historical sensor reading integrity.
3. **Idempotent Ingestion:**
   - Collection days use `get_or_create`.
   - Sensor readings use Django's `bulk_create(..., ignore_conflicts=True)` with composite unique constraint `(collection_day, time)` to safely handle repeated sync attempts.
