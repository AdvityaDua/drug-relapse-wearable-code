# Nudge Band backend — team handoff

Updated: 30 November 2026. This document is the authoritative handoff for the changes in this working tree. The older `DOCTOR_DASHBOARD_HANDOFF.md` and `API_CONTRACTS.md` contain useful legacy endpoint details but may describe older behavior; where they conflict, use this document and the code.

## Purpose and current boundaries

The Django REST API stores doctor-managed patient profiles, collection days, wearable readings and doctor review decisions. The proposal describes scheduled assessment sessions, physiological and contextual data, and future explainable risk assessment. Doctor-entered session context, consent records, and manual follow-up items are available; patient login, automatic escalation, model predictions, and explainability are not implemented. The existing chatbot is a separate general wellness chatbot; it does not retrieve patient readings. AI prediction remains commented out until Rajindra data collection is complete and a suitable model is developed and validated. Do not show a risk score or treat sensor observations as a diagnosis.

## Setup and migration

1. Install dependencies using `uv sync`. Set `DATABASE_URL` to the intended PostgreSQL database.
2. For local development set `DJANGO_DEBUG=true` in the environment. Never use development settings for real patient data.
3. For a deployment set a strong unique `DJANGO_SECRET_KEY`, `DJANGO_DEBUG=false`, `DJANGO_ALLOWED_HOSTS` (comma separated), `DJANGO_CORS_ALLOWED_ORIGINS` (comma separated full origins), and HTTPS. Configure SMTP with `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_HOST_USER`, `EMAIL_HOST_PASSWORD`, `EMAIL_USE_TLS`, and `DEFAULT_FROM_EMAIL`. Defaults use SMTP in non-debug mode. Only enable HSTS after verifying HTTPS for the whole domain; configure `DJANGO_HSTS_SECONDS` as appropriate.
4. Run `uv run python manage.py migrate`. This applies the study start date, review tables, and SimpleJWT token-blacklist migrations. Back up the target database and test the migration on a staging copy first. No migration has been run against a live database as part of this work.
5. Production defaults disable public doctor registration and require verified doctors. An authorized operator must provision user accounts and set `is_verified=True` using a controlled administrative process; no approval UI is implemented. `ALLOW_DOCTOR_REGISTRATION` and `REQUIRE_VERIFIED_DOCTORS` are explicit boolean environment overrides. Debug defaults are permissive for local development only.
6. Set up a shared cache and infrastructure-level rate limiting for production: the included DRF auth throttles default to process-local cache and are not sufficient as a distributed security boundary. Provision TLS/reverse proxy, monitoring, backups, access controls and logging before handling patient data.

Existing clients must replace both access and refresh tokens after a refresh. Token rotation now blacklists the refresh token just used, and outstanding-token/blacklist tables require migrations. Existing tokens issued before this change may remain valid until used or expired; plan session revocation and secret rotation appropriately. Password reset OTPs now use a cryptographic random source, attempts have basic IP-based throttling, and account existence is not disclosed by the reset request. Email delivery errors are logged; the request response is intentionally generic. Existing access tokens are not revoked by password reset.

## Authentication

`POST /api/auth/login/` accepts `{ "email": "...", "password": "..." }` and returns `{user, tokens: {access, refresh}}`. Use `Authorization: Bearer <access>` for protected endpoints. `POST /api/auth/token/refresh/` accepts `{refresh}` and returns new tokens. In production the doctor must be active and verified to access protected APIs. Public registration is disabled unless explicitly enabled.

## Patients and assessment days

- `GET /api/auth/patients/` returns the existing unpaginated array. Add `?paginated=true` for `{count,next,previous,results}`; combine with `search=<name or device id>`, `page`, and `include_inactive=true` as needed.
- `POST /api/auth/patients/` creates a patient visible to all authenticated doctors. `GET`, partial `PUT`, and `DELETE /api/auth/patients/{id}/` retrieve, modify, or deactivate the shared patient record. Deactivation affects all doctors.
- `study_start_date` is an optional `YYYY-MM-DD` field on the patient. It must be explicitly entered or updated; it is never inferred from account creation. Existing patients have `null` after migration.
- `GET /api/data/patients/{id}/days/` returns collection days, each with `study_day` derived from the explicit study start date, or `null` if unknown. The old `day` field still uses patient record creation and is retained only for compatibility. A date before the start can produce zero or a negative study day. The protocol mentions Days 1, 5, 9, 15, 21, and a Day 30 follow-up; confirm the actual approved protocol before presenting an adherence schedule. Sessions may be scheduled manually; no automatic protocol schedule or reminders are implemented.

## Upload and data sync

`POST /api/data/patients/{id}/upload/` accepts `{ "collection_day": 1, "readings": [{ "time": 1796000000, "hr": 75, "validHR": 1 }] }`, up to 1,000 readings. The day must belong to that active patient. The server validates readings and rejects server-managed or unknown fields. LSM6DSOX fields are supported. The remote sensor implementation allows multiple observations at the same timestamp and has no uniqueness constraint. Each upload inserts every submitted reading, including retries; the response count is the number inserted and `duplicates` is always 0. **Uploads are not idempotent:** do not retry blindly. Exactly-once sync requires a future stable device-generated reading ID and database constraint.

`GET /api/data/patients/{id}/ingestion-sync/?after_id=0&limit=100` returns `{results, next_after_id, has_more}` in server ingestion ID order, including late uploads whose device timestamps are older. Save `next_after_id` only after processing the entire response, request successive pages while `has_more` is true, and use that cursor on future polls. `limit` is 1–500. After an empty result retain the returned cursor. Start at 0 for a full initial sync. API uploads are serialized through a database gate so their IDs are committed in order; all reading creation paths must use that gate. Direct database inserts, external writers, or imports that bypass it invalidate this ordering guarantee. PostgreSQL concurrency and the actual mobile device must still be tested. This cursor tracks newly inserted readings, not edits to reviews or deleted readings. Fetch reviews separately. The older `sync/?after=` remains available but uses device time and may miss late uploads.

## Dashboard and review

All dashboard/review endpoints require an authenticated doctor; all doctors can access all active patients. A missing or inactive patient returns 404. Time fields named `time`, `from_time`, `to_time`, and `*_reading_time` are Unix seconds; `synced_at` and review timestamps are ISO 8601.

- `GET /api/data/dashboard/`: active-patient, collection-day and reading counts; latest observation and ingestion times; `review_counts` with pending/approved/declined totals.
- `GET /api/data/patients/{id}/dashboard/`: all-reading `statistics`, `review_counts`, `latest_reading`, and `approved_statistics`. The approved statistics contain `reading_count`, `mean_hr`, `mean_spo2`, `mean_body_temperature`, and `mean_gsr`. Existing `statistics` and `latest_reading` include pending and declined observations for backward compatibility. Approved statistics include only approved readings; HR and SpO2 averages additionally require their respective validity flag to be 1. Null averages mean unavailable, not zero. Display each population clearly.
- `GET /api/data/patients/{id}/records/`: paginated records with `review`, newest first. Optional filters: `status=pending|approved|declined`, `day_id`, `from_time`, `to_time`, `page`. Time bounds are inclusive. Invalid filters return 400.
- `GET /api/data/patients/{id}/records/{record_id}/`: raw reading, current `review`, and `review_history`.
- `POST /api/data/patients/{id}/records/{record_id}/review/`: `{ "status": "approved", "note": "Optional note" }`; status must be `approved` or `declined`, note has a maximum of 2,000 characters. Returns current decision with reviewer ID and time.
- `POST /api/data/patients/{id}/records/batch-review/`: `{ "record_ids": [1, 2], "status": "declined", "note": "Optional note" }`; 1–500 unique record IDs from the same accessible patient. Returns `{updated, status, reviewed_at}`. If any ID is missing or inaccessible, the whole batch returns 404 and no decision is applied. Duplicate IDs or invalid values return 400.

All readings begin pending. Decisions are shared among all doctors; another doctor can change a decision. Each request appends a history event, including repeated submissions, so do not automatically retry a review POST. Batch review allows review of a selected set, but it is not a collection-session approval model; the clinical team should confirm the right review granularity. No action resets a review to pending. Approval is a human data-review decision, separate from sensor validity flags and clinical diagnosis.

## Study and administration APIs

All patient APIs require a doctor using an active patient; lists use `{count,next,previous,results}`. They store information entered by doctors and do not give patients login credentials.

- `GET/POST /api/data/patients/{id}/sessions/`: create a scheduled session using `{"label":"Day 1", "scheduled_date":"2026-12-01", "context":{"questionnaire_version":"v1", "responses":{}}}`. Both date and context are optional. `GET/PATCH /sessions/{session_id}/` reads or updates it; set `completed_at` to an ISO timestamp when complete. Context is an unvalidated JSON object: the study team must agree the questionnaire, field schema, validation and privacy rules before use. Sessions do not automatically link to collection days or infer adherence.
- `GET/POST /api/data/patients/{id}/consent/`: append `{"status":"documented", "protocol_version":"v1", "note":"..."}` or `status: "withdrawn"`. This is a record of a staff action, not a signed consent form, consent verification, or automatic access restriction. The team must implement and follow its approved consent and withdrawal procedure.
- `GET/POST /api/data/patients/{id}/follow-ups/`: create `{"summary":"Clinician follow-up", "note":"...", "state":"open"}`. `GET/PATCH /follow-ups/{follow_up_id}/` may mark it `resolved`. These are manual tasks only; the system does not send a notification, identify emergencies, or escalate automatically.
- `GET /api/data/patients/{id}/daily-summary/?review=all|approved`: paginated per-collection-date averages and counts. HR and SpO2 averages require the associated validity flag. Dates are collection-day dates. No clinical thresholds are inferred.
- `GET /api/data/patients/{id}/export/?review=all|approved`: streamed CSV with all database sensor-reading fields, including IMU data. Columns follow the backend model and can change when sensor fields change; review events and session context are not included. Treat downloaded files as sensitive.
- Staff-only `PATCH /api/auth/admin/doctors/{doctor_id}/verification/` with `{"is_verified":true}` verifies or un-verifies a doctor. There is no per-patient assignment endpoint: authenticated doctors have shared access to patients.

The middleware records successful patient-specific API requests as actor, method, path and time without payloads. Assignment changes also create an event. This does not log list-level patient reads, authentication events, failed access attempts, model/database changes made outside the API, old activity, or before/after values. It is not a tamper-proof or complete compliance audit trail. Review decisions retain their own history. Configure appropriate retention and secure log access before a study.

## Remaining work and deployment conditions

- Every authenticated doctor can view and edit all active patient data. Before handling real data, the organization must explicitly approve this shared-access policy and configure doctor verification and infrastructure safeguards.
- Uploads are non-idempotent by design to retain legitimate same-timestamp measurements. A stable device-generated ID is required to safely distinguish retries from distinct readings.
- The upstream LSM6DSOX migration removes BNO055 database columns. Back up and assess any existing BNO055 data before applying it; this operation can destroy those values. Test migrations against a staging copy.


- Validate the ingestion cursor under concurrent PostgreSQL transactions and migrate all external writers to the same locking protocol; test against the actual firmware and mobile app.
- Obtain the approved consent text, withdrawal process, questionnaire, patient access model, assessment schedule, escalation responsibilities and retention policy. The generic endpoints above do not implement these policies and must not be represented as doing so.
- Establish secure doctor onboarding, shared-cache/infrastructure rate limiting, TLS, monitoring, backups, access/change auditing, token revocation and a security review before using real patient data. Validate actual SMTP delivery. Review third-party chatbot privacy before sending sensitive content.
- Confirm the correct review granularity and clinically appropriate handling of declined observations. Define complete research export needs and validate sensor data/units with the study team.
- AI prediction and explainability remain disabled until Rajindra data collection is complete, the model is developed and validated, and the clinical team authorizes integration. No prediction or emergency alert is currently provided.

## React frontend

The complete React frontend is in `dashboard/`. See [dashboard/README.md](./dashboard/README.md) for setup, the isolated synthetic demo, API mapping, frontend deployment and test instructions. Run `npm ci` then `npm run dev` from that directory to use the existing backend. Run `npm run demo` for a local test database and synthetic login. The frontend uses TanStack Query, Radix/shadcn source components, Tailwind and Zod; it preserves the backend's shared patient access and displays AI prediction as unavailable.

### Collection day review
The dashboard's Sensor records tab reviews an entire collection day, not individual readings. `GET /api/data/patients/{patient_id}/days/` includes `reading_count`, `approved_count`, and `declined_count`; pending is the remainder and a mixture is shown as Mixed. `POST /api/data/patients/{patient_id}/days/{day_id}/review/` accepts `{ "status": "approved" | "declined", "note": "optional" }` and records the decision and audit event for every currently uploaded reading in one transaction. This has no 500-reading batch limit. Later uploads remain pending and require review. Empty days cannot be reviewed. Existing individual endpoints remain available for compatibility. Deploy the backend before using this frontend against a live backend.

### EMA forms and nursing workflow
- Doctors create immutable questionnaires through `POST /api/data/ema/forms/` (GET lists active forms). Supply title, optional instructions, `study_days` (positive integer days; admission is day 1), and questions with unique IDs, labels, required flags, and types `short`, `range`, `single`, or `multiple`. Range has integer `min` and `max`; choices have `options`. These questionnaires are configurable and no research questions are supplied as an approved protocol. To change a questionnaire, create another form; editing/deactivation is not yet exposed, and all active forms are scheduled for all active patients.
- Patient admission date is a separate `admission_date` field. It is never inferred from enrollment or account creation. `GET /api/data/patients/{id}/ema/` returns scheduled days and responses. `POST` accepts `form_id`, `day`, `answers` keyed by question ID, and optional ISO `conducted_at` (defaults to server time). One submission per form/patient/day; scheduled date is snapshotted on submission, and audit fields identify the recorder. New admission-date changes recalculate uncompleted dates, but do not change completed records. No automatic notifications, missed-day handling, response correction, or EMA export is implemented.
- Staff administrators can create verified nursing accounts in Settings or through `POST /api/auth/admin/nurses/`; this must be done by a staff doctor. Nursing JWT accounts can list minimal patient identity/admission details and use the EMA endpoints; they cannot create questionnaires or call doctor dashboard APIs. Account recovery uses the existing password-reset flow. All active patients are visible to nursing accounts; this is not an assignment system.
- Apply migrations `users.0008` and `data.0009` before deploying. Demo nurse: `demo.nurse@example.test` / `NudgeTest2026!`; demo data resets at restart. Obtain protocol-approved questions, options, schedule and local operational approval before collecting study responses.
