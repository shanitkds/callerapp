# Caller mobile app (Flutter)

The Android app for the Incoming Call Identification & Customer History system. It is the main interface for both roles:

- **Admin**: dashboard with team reports, staff management, all customers and all calls.
- **Staff**: dashboard, customers, their own calls, call monitoring and the post-call form.

The design and every decision behind it are in [`../PROJECT_PLAN.md`](../PROJECT_PLAN.md) (section *Flutter App Design*). The backend is the Django project in [`../backend`](../backend).

> **Status.** Every screen and the API integration are built and tested against the real backend. **Call monitoring (detecting calls, the caller-ID and post-call notifications) has not yet been tested on a real Android phone.** Treat it as unverified until the [device test](#device-test-call-monitoring) passes.

---

## Requirements

| Tool | Version used |
|---|---|
| Flutter | 3.44 (Dart 3.12) |
| Android SDK | the one Flutter reports in `flutter doctor`; `minSdk` 26 (Android 8.0) |
| JDK | 17 |
| Backend | `../backend` running (Django + DRF) |

Only Android is supported. On other platforms the app runs, but the monitoring screen says it is unavailable.

## Setup

```sh
cd app
flutter pub get
cp env/example.json env/dev.json     # then edit it
```

### Configuration (`env/*.json`)

The server address is never in the code. It comes from a JSON file passed at build time:

```json
{ "API_BASE_URL": "http://10.0.2.2:8000/api", "ENV": "dev" }
```

| Key | Meaning |
|---|---|
| `API_BASE_URL` | The backend's base URL **including `/api`**. |
| `WS_URL` | Optional. The WebSocket address; by default it is derived from `API_BASE_URL` (`http://host:8000/api` → `ws://host:8000/ws/calls/`, `https` → `wss`). Release builds need `wss://`. |
| `ENV` | `dev`, `staging` or `prod`. Request logging (method, URL, status, time; never headers or bodies) is on only for `dev` in debug builds. |

Only `env/example.json` is committed; every other file in `env/` is git-ignored. If `API_BASE_URL` is missing or invalid, the app shows a configuration error screen instead of starting.

Which address to use:

| Where the app runs | `API_BASE_URL` |
|---|---|
| Android emulator, backend on the same PC | `http://10.0.2.2:8000/api` |
| Real phone on the same Wi-Fi | `http://<PC's LAN IP>:8000/api`, e.g. `http://192.168.1.20:8000/api` |
| Release build | `https://<your server>/api` (HTTPS is required) |

Plain `http://` works only in **debug** builds (`android/app/src/debug/res/xml/network_security_config.xml`). Release builds refuse it, and the app refuses to start with one.

## Running against the backend

1. Start the backend (from `backend/`, with the project's virtual environment):

   ```sh
   ..\env\Scripts\python.exe manage.py migrate
   ..\env\Scripts\python.exe manage.py create_admin --username admin --email admin@example.com --name "Admin"
   ..\env\Scripts\python.exe manage.py runserver 0.0.0.0:8000
   ```

   `runserver` serves the WebSocket too (daphne is installed), using an in-memory channel layer. In production, run `daphne -b 0.0.0.0 -p 8000 config.asgi:application` with Redis (`REDIS_URL` in `backend/.env`); gunicorn can't serve the WebSocket.

   For a real phone, also:
   - Add the PC's LAN IP to `DJANGO_ALLOWED_HOSTS` in `backend/.env`. With `DJANGO_DEBUG=True` and no value set, only `localhost`, `127.0.0.1` and `10.0.2.2` are allowed.
   - Allow port 8000 through the Windows firewall for private networks.

2. Run the app:

   ```sh
   flutter run --dart-define-from-file=env/dev.json
   ```

3. Log in with the Admin's **email and password**, create a staff account under **More → Staff**, then log in with that staff member's email on the phone that receives the calls.

## Architecture

```
lib/
├── main.dart                 # config check → API client → AuthProvider → app; also the background entry point
├── app.dart                  # MaterialApp.router, theme, opening screens from notifications
├── app_services.dart         # every service, created once (swapped for mocks in tests)
├── session_scope.dart        # per-user providers, rebuilt for each login
├── core/
│   ├── api/                  # the one Dio client, endpoints, JWT interceptor, error mapping, pagination
│   ├── config/               # API_BASE_URL / ENV from --dart-define-from-file
│   ├── permissions/          # Role, RoleGuard (routes and tabs), RecordRules (mirrors backend/core/permissions.py)
│   ├── routing/              # go_router, route constants, bottom-navigation shell
│   ├── storage/              # tokens and the cached user in flutter_secure_storage
│   ├── theme/ utils/
├── features/
│   ├── auth/                 # splash, login, AuthProvider
│   ├── dashboard/            # call stats, timeline, Admin team and pipeline reports
│   ├── staff/                # Admin: staff list, detail, create/edit, activate/deactivate
│   ├── leads/                # customers: list/search/filter, detail with call history, create/edit
│   ├── pipelines/            # pipeline list for pickers and filters; Admin: create, rename, delete
│   ├── calls/                # call list and filters, detail, post-call form
│   ├── monitoring/           # native bridge, background worker, outbox, Monitoring screen
│   └── profile/              # profile, Admin "More" menu, logout
└── shared/                   # widgets and choice labels used across features
```

Each feature has `models/`, `services/` (HTTP only), `providers/` (state, `ChangeNotifier`) and `screens/`. Widgets talk to providers, providers to services, and services to `ApiClient.dio`.

- **One HTTP client.** `ApiClient.dio` is the only Dio instance in the UI. The background monitor runs in its own Flutter engine and has its own instance, built by the same `ApiClient.init`.
- **Errors.** `ApiClient.guard` turns every failure into an `ApiException` (code, message, HTTP status, per-field errors) read from the backend's `{"error": {code, message, details}}` envelope.
- **Roles.** `RoleGuard` is the only place that decides which routes and tabs a role gets. The backend's permissions remain the real enforcement.

## API integration

All paths are in `lib/core/api/api_endpoints.dart`.

| Feature | Endpoints |
|---|---|
| Auth | `POST /auth/login/` (email + password), `POST /auth/refresh/`, `POST /auth/logout/`, `GET /auth/me/` |
| Staff (Admin) | `GET/POST /staff/`, `GET/PATCH /staff/{id}/`, `POST /staff/{id}/status/` |
| Customers | `GET/POST /leads/`, `GET/PATCH /leads/{id}/`, `GET /leads/{id}/calls/`, `GET /caller/lookup/` |
| Pipelines | `GET /pipelines/` (everyone); Admin: `POST /pipelines/`, `PATCH/DELETE /pipelines/{id}/` |
| Calls | `GET /calls/`, `GET /calls/{uuid}/`, `POST /calls/{uuid}/complete/` |
| Monitoring (background) | `POST /calls/start/`, `POST /calls/{uuid}/answer/`, `POST /calls/{uuid}/end/`, `GET /calls/{uuid}/caller-details/` (fallback) |
| Live connection | WebSocket `ws/calls/` (`lib/core/realtime/realtime_client.dart`): JWT in the first message; the server pushes the caller's details when a call is answered |
| Dashboard | `GET /stats/calls/`, `/stats/calls/timeline/`, `/stats/staff/`, `/stats/pipelines/`; totals from list `count`s |

**Tokens.** The access and refresh tokens are kept in `flutter_secure_storage`.
- On a 401, `AuthInterceptor` refreshes once; parallel requests wait for the same refresh, and the request is retried.
- Refresh tokens rotate. If the other engine already rotated the token, the interceptor retries with the stored one.
- If the refresh token itself is refused, the session ends and the app returns to login.

**Conflicts the screens handle:**
- `PHONE_ALREADY_EXISTS`: the matching customers are shown. The user opens one or adds another person on the same number.
- `LEAD_MODIFIED`: the latest version is reloaded.
- `INVALID_CALL_TRANSITION` and `VALIDATION_ERROR`: the message appears under the matching field.

## Call monitoring (Android)

Monitoring is switched on and off on the phone (**Monitor** tab). The server has no monitoring settings. Kotlin code: `android/app/src/main/kotlin/com/caller/app/`.

1. **`MonitoringService`** is a foreground service with a permanent "Call monitoring is on" notification. It watches the phone state: ringing, answered, ended.
2. **The number** comes from `CallerScreeningService` (Android 10+, when Caller is the caller ID app), the phone-state broadcast, or the call log. All three need permissions the Monitor tab asks for.
3. **Sending.** Each call gets its own ID. A background Flutter engine (`monitoringEntrypoint` in `main.dart`) sends it to `/calls/start|answer|end/`.
   - Every event goes into an on-phone queue first (sqflite, `call_events.db`) and is sent in order.
   - Offline, events wait and are retried after 15 s, 30 s, 1 min, 2 min, then every 5 min.
4. **Caller card over the call screen** ("Display over other apps"):
   - While the phone rings: a compact card with the customer's name, "New caller" or "N customers on this number".
   - Once the call is answered, it expands to the customer's full details: number, pipeline, location, address, total calls, last call and result, follow-up (in red when overdue) and customer since. With several matches it lists them.
   - Drag it up or down; **Open in Caller** shows the customer in the app; **×** closes it. It disappears when the call ends.
   - **How the details arrive:** the background engine keeps a WebSocket open while monitoring runs, and the server pushes the details as soon as `/answer/` is saved. If nothing arrives within 3 s (socket down, phone just woke up), they are fetched over HTTP. The Monitor tab shows which way they came ("via WebSocket" or "via HTTP fallback").
   - When the permission is missing or the phone is locked, the same details appear in the caller ID notification instead. Tapping that notification opens this call's post-call form (it can be filled in during the call and saved once the call ends).
5. **"Complete the call record" notification.** Shown once the server has saved the ended call. Tapping it opens the post-call form.
   - **New caller:** enter their details; they are saved as a new customer with the call.
   - **Saved customer:** their details are shown prefilled to fill in what is missing or correct it (Staff rules apply; the phone is changed on the customer screen). Changes are saved with the call in one step; if someone else changed the customer meanwhile, their version is loaded instead. Forms still to complete are also listed on the Monitor tab and under **Calls → Forms pending**.
6. **Logout or an expired session** stops monitoring and removes the call notifications.
   - Events not yet sent stay queued for the same user.
   - Under another user's login they are never sent.

Background apps can't open a screen on modern Android, so the caller card is an overlay window and the post-call prompt a notification. Nothing with customer details is shown over the lock screen; notifications there show only a generic text.

**Permissions the Monitor tab asks for:** Phone (`READ_PHONE_STATE`), Call log (`READ_CALL_LOG`), Notifications (Android 13+), the caller ID role (Android 10+) and an exemption from battery optimisation.

The app uses `READ_CALL_LOG`, so it is meant for **private APK distribution, not Google Play**.

**Logs.** Monitoring logs every event to Logcat:

```sh
adb logcat -s CallerMonitor
```

### Device test (call monitoring)

This has **not been done yet**. Use a real phone, not an emulator, and note the phone model and Android version for each result. The tabs show the server's data.

1. Monitor tab: press **Start monitoring** and allow everything it asks for: the phone, call log and notification permissions, the caller ID role, "Display over other apps" and no battery limits. Then check the **Phone access** switches: each one shows on, and switching one off opens its own Android settings page; after turning it off there and coming back, the switch shows off.
2. Call the phone from a saved customer, an unknown number and a hidden number. Check that:
   - while it rings, the caller card shows the right name, "New caller" or the matches
   - after answering, the card shows the full details, and the Monitor tab says "Caller details loaded · via WebSocket"
   - the card can be dragged, **Open in Caller** opens the customer, and the card disappears when the call ends
   - with the phone locked, or with "Display over other apps" off, the caller ID notification shows the same information instead
   - the number and its source appear on the Monitor tab
   - with the backend's WebSocket unreachable (e.g. a proxy without WebSocket support), the details still arrive "via HTTP fallback"
3. Make one answered, one missed and one rejected call. Check that:
   - the outcome and duration are right in **Calls**
   - a "Complete the call record" notification appears for each and opens its form
4. Lock the screen, swipe the app away and wait over 10 minutes. Are calls still detected and saved?
5. Turn on airplane mode during a call, then turn it off. Do the queued events go out? Turn Wi-Fi off and on while monitoring: the next answered call should again say "via WebSocket".
6. Make a second call during a call, and an outgoing call. Are they only logged, not saved?
7. Log out. Do the monitoring and call notifications disappear?
8. Dual SIM, if available: are calls to both SIMs detected?

Known limits:
- Some phone makers (Xiaomi, Oppo, Vivo and others) also need "autostart" or "no restrictions" set for the app in their own settings.
- Monitoring does not restart by itself after a reboot.

## Testing

```sh
flutter analyze
flutter test
```

The tests use mocks (mocktail) and in-memory fakes, with no server and no phone. They cover:
- error mapping, the JWT refresh and retry rules, the role guard and the record rules
- model parsing against sample backend JSON
- dashboard, staff, customer and call screens, including conflicts and the post-call form
- the background sender: order, offline retries, dropped requests, a session that ended, the per-user queue and the notification reports
- the on-phone queue's SQL (`sqflite_common_ffi`)
- the WebSocket client with a fake socket: auth, ping, reconnect, an expired token leading to a refresh, pushed and requested details
- the caller details after an answer: over the socket, the HTTP fallback, a failed fallback, no popup for old replays
- opening a screen from a notification

## Building the APK

### Debug (for testing)

```sh
flutter build apk --debug --dart-define-from-file=env/dev.json
# → build/app/outputs/flutter-apk/app-debug.apk
```

### Release

1. Create the server config `env/prod.json` (git-ignored) with an **https** address:

   ```json
   { "API_BASE_URL": "https://calls.example.com/api", "ENV": "prod" }
   ```

2. Create a signing key once and keep it safe. Every update must be signed with the same key, or phones will refuse to install it.

   ```sh
   keytool -genkey -v -keystore caller-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias caller
   ```

3. Create `android/key.properties` (git-ignored, never commit it):

   ```properties
   storeFile=C:/path/to/caller-release.jks
   storePassword=...
   keyAlias=caller
   keyPassword=...
   ```

4. Build:

   ```sh
   flutter build apk --release --dart-define-from-file=env/prod.json
   # → build/app/outputs/flutter-apk/app-release.apk
   ```

Without `android/key.properties`, the release build is signed with the debug key. Gradle logs a warning about it, which is visible with `flutter build apk --release -v`. Such an APK is only for trying the release build and must not be given to users.

A release build takes a long time on a first run (about 18 minutes on the development PC) and the APK is about 50 MB.

**Installing.** Copy the APK to the phone and open it; Android asks to allow installs from that source. Or use `adb install build/app/outputs/flutter-apk/app-release.apk`.

## Troubleshooting

| Problem | Check |
|---|---|
| "Configuration error" screen | Run with `--dart-define-from-file=env/<name>.json`, and check that the file has `API_BASE_URL`. |
| "Can't reach the server" on a phone | Is the backend on `0.0.0.0:8000`? Is the LAN IP in `DJANGO_ALLOWED_HOSTS`? Is the firewall open? Are the PC and phone on the same Wi-Fi? |
| HTTP 400 "Bad Request" from Django | The host isn't in `DJANGO_ALLOWED_HOSTS`. |
| Release build can't connect | It needs `https://` (and `wss://` for the WebSocket). |
| Caller details always "via HTTP fallback" | The WebSocket isn't reachable: in production check daphne is running (not gunicorn), Redis is set, and the HTTPS proxy passes WebSocket upgrades for `/ws/`. |
| No caller card | **Phone access → Display over other apps** must be on; the card isn't shown on a locked phone (the notification is used). |
| Calls not detected | Monitor tab: is it on? Under **Phone access**, check the **Phone** switch is on. Check `adb logcat -s CallerMonitor`, and the phone maker's battery or autostart settings. |
| Gradle runs out of memory | `android/gradle.properties` limits the heap to 2 GB; close other programs or raise `-Xmx`. |
