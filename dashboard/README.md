# Nudge clinical dashboard

A complete React and TypeScript frontend for this repository's current doctor APIs. Uses TanStack Query for server state, shadcn/ui-style source components built on Radix UI and Tailwind, and Zod for runtime API and form validation. UI state uses React hooks; auth is held per tab in sessionStorage. All authenticated doctors share the patient workspace, matching the backend.

## Run with the deployed backend

```bash
cd dashboard
npm ci
npm run dev
```

Open http://127.0.0.1:5175 and sign in with an existing, active and verified doctor account. The development server proxies `/api` to `https://backend.wearable.advitya-dua.dev`, which avoids local CORS and keeps tokens out of URLs. It does not change or bypass backend verification. A working login and applied backend migrations are required. The backend hostname fix remains a separate pre-existing working-tree edit.

For another backend, set `API_PROXY_TARGET=http://127.0.0.1:8000` when starting the Vite server. Do not expose the development server to the public internet.

## Run an isolated demonstration

Install the backend's Python dependencies into `../.venv` first, then:

```bash
npm run demo
```

Open http://127.0.0.1:5175. Sign in with:

- Email: `demo.clinician@example.test`
- Password: `NudgeTest2026!`

The demo starts Django on 127.0.0.1:8765 with a new temporary SQLite database and synthetic patient data, and starts Vite for the local demo. It never opens the database configured by `DATABASE_URL`. It is not a production deployment. Stop it with Ctrl+C. Changes reset when the backend restarts; temporary database directories are outside the repository. `NUDGE_PYTHON` can override the Python executable used by this launcher. Use only one demo/test server at a time on these ports.

## Build and deployment

```bash
npm run build
npm run preview
```

For Vercel, create a **separate frontend project** from this repository with root directory `dashboard`, framework Vite, build command `npm run build`, and output directory `dist`. Keep `VITE_API_BASE_URL` empty so `dashboard/vercel.json` proxies API requests to the existing backend. No backend secrets belong in frontend environment variables. The existing backend Vercel project should retain its original root and Django settings.

For other static hosts, either configure the equivalent `/api` proxy or set `VITE_API_BASE_URL=https://backend.wearable.advitya-dua.dev` at build time and allow the frontend origin in Django's CORS settings. Rebuild after changing Vite variables. Hash-based routes do not require an SPA fallback rewrite. Production preview needs the API proxy or a full `VITE_API_BASE_URL`; `vite preview` does not include the development proxy.

## Implemented screens

| Screen | Backend contract |
| --- | --- |
| Login and password recovery | `/api/auth/login/`, `/forgot-password/`, `/reset-password/`, `/token/refresh/` |
| Workspace overview | `/api/data/dashboard/`, paginated patient list |
| Patient list | `/api/auth/patients/?paginated=true&search=...&include_inactive=...&page=...` |
| Add, edit, deactivate, reactivate patient | Patient POST, partial PUT, DELETE, and `is_active` restoration via PUT |
| Patient summary and charts | Patient dashboard, paginated daily summary; approved-only population is the default |
| Sensor record list | Status, collection-day ID and observation-time filters; server pagination |
| Record inspection and review | All raw sensor fields including LSM6DSOX, decision history, single and batch review |
| Collection days | Day listing, day creation, authenticated JSON downloads |
| Assessment sessions | Create/edit scheduled date and contextual notes; complete session |
| Consent records | Append documented/withdrawn protocol events |
| Follow-ups | Create/edit, resolve/reopen manual items |
| Exports | Authenticated CSV blob download, approved-only or all readings |
| Account settings | Profile update, password change and staff-restricted verification by account ID |
| Wellness assistant | Conversation pagination, history, messaging and confirmed deletion |

Server field errors, empty states, loading states, retry controls and pagination are implemented. No patient record or response cache is persisted to disk. Logout clears tokens and the query cache. Concurrent expired requests share one refresh request; rotated access and refresh tokens are stored together. Mutations are not automatically retried, preventing duplicate review history and non-idempotent creates. CSV/JSON are downloaded using authenticated requests rather than public links. Record validity flags are honored; missing values display as unavailable, not zero. Session context keys unknown to the UI are preserved when editing notes.

## Important backend limitations reflected in the interface

AI risk prediction is a disabled explanatory panel until Rajindra collection and model validation are complete. The wellness assistant is a separate existing general-guidance service and cannot access sensor readings. The UI does not pretend to generate clinical predictions or emergency alerts. Its model may fail with 503, which is shown as a recoverable error.

Consent recording does not enforce signed consent or access withdrawal. Follow-ups do not send notifications. Assessment notes are doctor-entered context, not a validated patient questionnaire. Clinical thresholds and treatment recommendations are not invented. Uploading device data remains a companion-app responsibility; the frontend consumes server data and does not connect to BLE. Repeated timestamps remain distinct readings. Server validation, permissions and migration readiness remain necessary.

The backend profile API does not expose an `is_staff` flag or staff directory. Verification actions therefore identify an account by ID, label themselves staff-only, and show the backend's permission error for non-staff users. Public registration is intentionally not advertised because it is disabled by default in production.

## Validation

```bash
npm test
npx playwright install chromium
npm run test:e2e
npm run build
```

The Playwright suite starts the isolated synthetic Django/Vite environment and tests real API behavior rather than stubbing successful saves. It covers login/logout, patient creation/edit/deactivation/reactivation, review inspection and approval, sessions, follow-ups, consent, authenticated export, profile editing and responsive layout. The unit tests cover refresh serialization, signed-out refresh races, HTML errors and server validation messages. The demo assistant uses an explicitly labelled local synthetic response and never calls a language model. The production assistant still requires its configured model service. The demo uses a fresh random signing key, so its login tokens cannot authenticate against production.

Source components live in `src/components/ui`; `components.json` and the `@/` alias support future shadcn additions. Keep generated `dist`, node_modules and browser test artifacts out of Git.

### Verification in this workspace

TypeScript/production builds and four API-client unit tests passed. The automated Playwright runner could not launch Chromium because the macOS sandbox denies its Mach port registration; this is an environment blocker, not a passing browser suite. Connected-browser checks against the isolated Django demo confirmed login, patient creation/deactivation/reactivation, record filtering, batch approval and stored review history, session creation/completion, follow-up creation/resolution, consent recording, CSV export and responsive widths at 320, 768, 1024 and 1440 pixels. No browser console errors were observed during those checks. Profile updates, logout, and the explicitly labelled local assistant response were also verified through the connected browser. The checked-in Playwright suite can run outside this sandbox. Live production credentials and the external language-model service have not been tested.

The production-backend development proxy was also attempted from this workspace, but its process could not resolve `backend.wearable.advitya-dua.dev` (ENOTFOUND). This does not establish the backend’s public availability. The supplied proxy and production rewrite configuration must be verified from the eventual frontend deployment or a local terminal outside that restriction. No live patient credentials were used, no production patient data was modified, and the frontend has not been published or pushed as part of this implementation.

EMA demo: sign in as the demo doctor to create a questionnaire under **EMA forms**, then sign in as `demo.nurse@example.test` (password `NudgeTest2026!`) to conduct it for a sample patient. Demo admission dates are synthetic; restarting resets all forms and responses. Real deployment requires the new backend migrations and staff-created nursing accounts.
