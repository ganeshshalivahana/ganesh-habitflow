# HabitFlow (Android, Flutter WebView)

HabitFlow Android app. `lib/main.dart` is a thin Flutter shell that runs the
bundled web app (`assets/index.html`) in a WebView, so every screen/behaviour
matches the web version exactly. All CSS/JS/fonts are **bundled locally**
under `assets/vendor/` (downloaded copies of the Tailwind Play CDN build,
Three.js r128 + post-processing, Supabase JS 2, jsPDF and Inter/JetBrains
Mono woff2) — the app UI works fully offline. The only runtime network calls
are the optional features below.

## Features

- Dashboard, Habit Studio, Tasks workspace (list/board/calendar/table),
  Calendar, Analytics (chart + PDF report), Journal, Focus timer, Goals,
  coach insights, command palette, streak shields/XP — all in the bundled
  web app, with localStorage persistence (survives app restart).
- **Native habit reminder notifications** (Android): daily notifications at
  each habit's reminder time, scheduled via `flutter_local_notifications`
  (inexact alarms — no exact-alarm permission needed), driven by a
  `HabitFlowNative` JavaScriptChannel bridge. Permission is requested only
  when you turn reminders on in Settings. An in-app banner also fires while
  the app is open.
- **Secure credential storage**: the Supabase URL/anon key/vault ID and the
  Todoist token are stored in Android Keystore-backed secure storage
  (`flutter_secure_storage`), never in the localStorage state blob or in
  exports/backups. Legacy plaintext values are migrated automatically on
  first launch of this build.
- **Optional Supabase cloud sync** (off by default): bring your own Supabase
  project + anon key + a *private* Sync Vault ID (required; there is no
  shared default vault). Restrict your vault row with the RLS SQL shown in
  Settings. There is no login system — the vault ID is the access secret,
  so treat it like a password.
- **Optional Todoist import**: paste a Todoist API token in Tasks to import
  projects/tasks (stored securely, see above).
- Light/dark themes (status bar follows), loading spinner + load-error
  screen with Retry, Android Back stepping through in-app history.
- In-app Privacy Policy (Settings → Privacy Policy) and `PRIVACY_POLICY.md`
  in this repo (host it publicly for the Play Console).

## Build & run

```powershell
cd C:\src\habitflow
flutter pub get
flutter analyze
flutter test
flutter run                 # debug, needs a device/emulator
flutter build apk --release # signed release APK (see Signing)
flutter build appbundle --release   # Play Store uploadbundle
```

Release APK: `build\app\outputs\flutter-apk\app-release.apk`
Play bundle: `build\app\outputs\bundle\release\app-release.aab`

## ⚠️ Signing — back this up

The release build is signed with an upload keystore generated for this
project:

- `android\app\upload-keystore.jks` (alias `upload`)
- `android\key.properties` (passwords + alias; **both files are git-ignored**)

**Copy both somewhere safe outside this folder (password manager / backup).**
If you lose them you can never publish an update to the same Play listing
(you would have to create a new listing). `android/app/build.gradle.kts`
reads `key.properties` when present and falls back to debug signing on
machines without it (fresh clones/CI).

## Project layout

- `lib/main.dart` — Flutter shell: WebView, load error/retry + timeout,
  back handling, `HabitFlowNative` bridge (secure storage, notifications,
  status bar).
- `assets/index.html` — the HabitFlow web app (single-file app).
- `assets/vendor/` — bundled JS/CSS/fonts (offline). Re-download/refresh
  these if you upgrade the web app's libraries; keep the `<script>` order
  in `index.html` (Three.js post-processing files depend on load order).
- `assets/sw.js`, `assets/manifest.json`, icons — PWA assets used when the
  same `index.html` is served over HTTPS in a browser.
- `test/widget_test.dart` — smoke tests (error view/retry, reminder IDs).
- `LAUNCH_CHECKLIST.md` — audited launch checklist with current status.

## Permissions (AndroidManifest)

- `INTERNET` — only for optional Supabase sync / Todoist import.
- `POST_NOTIFICATIONS` — requested at runtime only when reminders are turned on.

No location/contacts/camera/mic permissions.

## Known limitations

- Notifications use inexact alarms, so a reminder may fire a few minutes
  late under aggressive battery optimisation.
- Supabase sync is vault-based (no per-user accounts/RLS auth). For a
  multi-user launch, implement Supabase Auth + per-user RLS policies.
- The Todoist import and Supabase sync need internet; everything else is offline.
- Never put a Supabase **service-role** key in this app — it is a public
  client; only the anon key (with RLS) belongs here.
