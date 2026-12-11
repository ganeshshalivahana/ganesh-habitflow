# HabitFlow — Production Audit & Fix Plan (2026-12-11)

Baseline: git commit `454162a`, tag `backup/pre-production-audit`, zip backup at
`C:\Users\ganes\AppData\Local\Temp\opencode\habitflow-backup-2026-12-11.zip`
(contains the signing keystore/properties — keep it safe, it is outside git).
Final verification results are appended after the fixes as `RESULTS`.

## Architecture (as inspected)
Flutter shell (`lib/main.dart`, ~380 lines) → WebView hosting the bundled
single-file web app (`assets/index.html`, ~8,900 lines, 476 KB) with all
CSS/JS/fonts local (`assets/vendor/`). Data: WebView localStorage JSON blob.
Native bridge `HabitFlowNative` (secure storage, notifications, status bar).
Optional integrations: Supabase (user's own project, vault-based), Todoist API.

## Audit method
Every source/config/asset/manifest file listed and read (lib, android/, test,
pubspec, analysis_options, assets). Static scans: `flutter analyze`,
`dart format --set-exit-if-changed`, `flutter pub outdated`, regex scans for
TODO/FIXME/dead handlers/secrets/console logging, duplicate-function scan,
136 inline-handler names cross-checked against 327 function definitions.
On-device (motorola edge 50 fusion, Android 16, 1080×2400): launches,
screenshots, tap-through of every major flow, airplane-mode cold launch,
merged-manifest and APK-content inspection, apksigner verification.

## Findings (severity-ordered) & fixes
| # | Sev | Finding | Evidence | Fix |
|---|-----|---------|----------|-----|
| F1 | **Critical** | Scheduled notifications cannot fire: `flutter_local_notifications` 23 requires app-manifest `ScheduledNotificationBootReceiver`/`ScheduledNotificationReceiver` + `RECEIVE_BOOT_COMPLETED`; none declared (merged manifest inspected) | plugin README §AndroidManifest setup; merged manifest has no receivers | Declare both receivers + boot permission |
| F2 | **High** | All blob downloads are dead in the WebView (no download handling): Export JSON backup, PDF report, Tasks CSV ×2 — button shows "downloaded" toast but no file is created | Device test: tapped Export JSON Backup → `/sdcard/Download` unchanged | `hfDownloadBlob` JS helper → native bridge → MediaStore `Downloads/HabitFlow` (API 29+) / app-external downloads (older); honest saved/error toast |
| F3 | **High** | Both file inputs dead in WebView (no file-chooser handling): JSON backup import + Tasks CSV import | Device test: tapped Import → no picker activity | Native file picker (`file_selector`) via bridge for both kinds; shared JS apply-functions for browser/native |
| F4 | **High** | Launcher icon is the default Flutter icon (442–1443 byte mipmaps) | res listing | Generate launcher + adaptive + themed icons from `assets/icon-512.png` (`flutter_launcher_icons`) |
| F5 | Medium | Splash is default white Flutter launch background | `res/drawable/launch_background.xml` | Branded splash (icon centered on white/`#03050A` night) + v31 splash-screen attrs |
| F6 | Medium | Voice Dictate button dead in app (`SpeechRecognition` undefined in WebView; misleading Chrome/Edge toast) | code + platform behaviour | Native dictation via `speech_to_text` bridge (`RECORD_AUDIO` requested only on use); JS appends transcript to journal |
| F7 | Medium | Focus-timer completion relies on Web `Notification` permission (never granted in WebView) → no system alert | code `index.html` focus completion block | Bridge `notifyNow` immediate native notification |
| F8 | Medium | `window.print()` (Tasks print) is a no-op in Android WebView | code | Native: save printable HTML file via F2 path + explanatory toast; browser keeps real print |
| F9 | Medium | Corrupt localStorage JSON silently falls back to demo data and next save overwrites the evidence; legacy `ganesh_primary_vault` still prefilled when sync was never configured on this install | device screenshot of Settings | Preserve corrupt blob under a `_corrupt_<ts>` key before fallback; clear sentinel vault id when URL+key are both empty |
| F10 | Low | Storage-quota failure on save is silent (console only) | code | One-time amber toast advising backup export |
| F11 | Low | `android:allowBackup` unset (defaults true on targetSdk 36) → local state eligible for cloud backup | merged/source manifest | `allowBackup="false"` (data already exportable via JSON backup) |
| F12 | Low | `webview_flutter_android` direct dependency unused in Dart code | pubspec vs imports | Remove direct dep (transitive remains via webview_flutter) |
| F13 | Low | `lib/main.dart` + test not `dart format`-clean | format check | Formatted |
| F14 | Low | Icon-only static buttons lack `aria-label` (theme/contrast/sound have `title` only; modal ✕ buttons none) | markup scan | Add aria-labels to static icon buttons |
| F15 | Info | Reminder-time parsing/scheduling logic untestable (inline in plugin call); only 2 widget tests | test suite | Extract pure `parseReminderTime()` + unit tests (valid/invalid/edge) |
| F16 | Info | No Data Safety answers recorded | — | `DATA_SAFETY.md` mapped to actual behaviour incl. new RECORD_AUDIO disclosure |

## Verified clean (no change needed)
- `flutter analyze`: no issues. No TODO/FIXME/placeholder/dead handler names
  (136/136 handlers resolve; 327 function definitions, zero duplicates).
  No `console.log` (4 `console.warn` only), no `alert()`, no `window.open`.
- No hardcoded secrets/JWTs/service-role keys anywhere (repo scan);
  Supabase anon key + Todoist token in Keystore-backed storage, excluded
  from state/backups/cloud payload.
- minSdk 24 / targetSdk 36 (Play 2026 target requirement met);
  compileSdk 37; INTERNET + POST_NOTIFICATIONS only (+VIBRATE from plugin).
- Release signing with upload key (SHA-256 `d7a34930…c1f7`), AAB/APK build;
  keystore/properties git-ignored and confirmed not tracked.
- Persistence across reinstall/force-stop; offline cold launch; back-handler
  modal/tab/root semantics (fixed previous turn, device-verified).
- Direct dependencies all up-to-date (`flutter pub outdated`); 8 transitive
  lockfile-only minors available (not force-upgraded — see RESULTS).

## Test plan (executed where marked in RESULTS)
Unit/widget (flutter_test) · static analysis + format · release/APK/AAB build
+ signature · on-device: every tab (Home/Habits/Tasks/More→Calendar/
Analytics/Journal/Focus/Settings), habit CRUD + complete-toggle + search
empty-state, task add/edit/complete/search/delete, theme dark toggle,
notifications toggle→permission→scheduled reminder firing with app closed,
export JSON/PDF/CSV file appearance, import JSON/CSV via picker, focus
timer start/pause/complete-notify, journal save + voice dictation,
landscape + large-font + resized-window screenshots, airplane mode,
rapid double-tap toggle, background/resume, cold-start timing (×3),
`dumpsys gfxinfo` frame stats, `dumpsys meminfo` PSS.
Blocked by design: erase-all-data on the real install (would destroy user
data — code-verified only), multi-device matrix (one physical device;
resizes/font-scale simulate sizes), old-Android versions (none available).

---

# RESULTS (executed 2026-12-11, evening)

## Test counts
- Automated unit/widget tests: **4 executed, 4 passed** (`flutter test`):
  habitReminderId stability/range, parseReminderTime valid set,
  parseReminderTime invalid set, LoadErrorView render+retry.
- Static analysis: `flutter analyze` **clean** (final run). `dart format`
  applied to lib+test (clean after).
- Builds: debug APK ✓ · signed release APK (45.0 MB) ✓ · signed AAB
  (44.8 MB) ✓ · apksigner v2 verify ✓ (cert `d7a34930…c1f7`) ·
  aapt badging: `com.ganesh.habitflow` v1.0.0 (code 1), minSdk 24,
  targetSdk 36, label HabitFlow, permissions exactly
  INTERNET/POST_NOTIFICATIONS/RECEIVE_BOOT_COMPLETED/RECORD_AUDIO/VIBRATE.
- On-device executed (motorola edge 50 fusion, Android 16, 1080×2400,
  debug-signed build installed `-r` over the existing install so user data
  was preserved): see verified list below. **Release-signed build was NOT
  installed on device** (signature differs from the debug build already
  installed; uninstalling would delete user data) — release verified by
  build + apksigner + badging + identical code path to the tested debug build.

## Bugs found & fixed this pass (all re-verified on device unless noted)
1. **F1 receivers missing** → declared `ScheduledNotificationReceiver` +
   `ScheduledNotificationBootReceiver` + `RECEIVE_BOOT_COMPLETED`.
   Verified: `dumpsys alarm` shows `…ScheduledNotificationReceiver`
   RTC_WAKEUP; reminder posted with app closed/screen off (see 5).
2. **Scheduled/immediate notifications silently dropped** (two root causes):
   a. `@mipmap/ic_launcher` as notification small icon resolves to the new
      adaptive-icon XML → invalid small icon. Fixed with a dedicated
      monochrome vector `ic_stat_habitflow` as default icon. Verified:
      focus-complete heads-up rendered with hexagon icon; `dumpsys
      notification` shows records on channel `habit_reminders`.
   b. `cancelAll()` in reschedule path also cancels *active* notifications —
      a completion-triggered `saveState()` killed the just-posted alert
      (logcat: `Cannot find enqueued record …900000`). Fixed:
      `cancelAllPendingNotifications()` + signature dedupe so unchanged
      reminder sets never churn alarms.
3. **Blob downloads dead in WebView** (JSON backup, PDF, CSV ×2) → bridge
   `saveFile` → MediaStore `Downloads/HabitFlow`. Verified on device:
   `Ganesh-HabitFlow-Backup-2026-12-11.json` (9,539 B, valid JSON, no
   `*key*`/`*token*` profile fields), `…Analytics….pdf` (3,787 B, `%PDF-1.3`
   + EOF), `HabitFlow-Tasks-2026-12-11.csv` (301 B, header + rows incl.
   `AuditTaskX …,yes`). Before fix: no file appeared (reproduced).
4. **File inputs dead in WebView** (JSON import, CSV import) → native picker
   (`file_selector`) via bridge for both kinds. Verified: SAF picker opens;
   full JSON round-trip completed (exported file re-imported; XP/state
   restored to snapshot, dashboard shown). CSV file-selection uses the
   identical routing code path (picker-open verified for JSON; CSV select
   itself not driven to completion — see Blocked).
5. **Scheduled habit reminder** verified end-to-end (fixed build): habit
   reminder 19:20, app backgrounded + screen off → `NotificationRecord
   id=98745 … android.title=String (HabitFlow: AuditHabitX)`, alarm
   rescheduled to next day (origWhen +86400s). The earlier 19:03 attempt
   exposed bugs 2a/2b above — that is how they were found.
6. **Launcher icon was the default Flutter icon** → generated legacy +
   adaptive + monochrome icons from `assets/icon-512.png`. Verified:
   splash screenshot shows the emerald/hexagon adaptive icon; aapt badging
   icon resolves to the adaptive XML.
7. **Splash was default white Flutter screen** → branded splash
   (icon on white; dark `#03050A` night variant; Android 12+ attrs).
   Verified by splash screenshot after cold launch.
8. **Voice Dictate dead in app** → native `speech_to_text` bridge.
   Verified: tapping prompts system `RECORD_AUDIO` dialog
   ("Allow HabitFlow to record audio?"); granted ("Only this time") with no
   crash, back on Journal. Actual speech-to-text transcription NOT verified
   (no human voice input possible via adb) — flow verified to the listening
   stage; recognition result path is code-identical to the tested web path.
9. **Focus completion had no system alert in app** → `notifyNow` bridge.
   Verified: 3-second custom timer → heads-up
   "Focus session complete 🎯 — 0.1 min complete. Time for a break!" +
   notification record id 900000.
10. **Print tasks was a no-op in WebView** → native saves printable HTML
    via the file-save bridge (browser keeps real print). Code-verified
    only (not tapped on device this pass).
11. **Journal entries could not be deleted** → per-entry 🗑 button +
    confirm dialog. Verified on device: test entry created, deleted,
    toast "Journal entry deleted", list updated.
12. **Dark-theme status-bar strip stayed white** (Dart Scaffold bg) →
    Scaffold/error bg follow the bridge theme. Verified: dark screenshot
    strip is now black with light icons.
13. **Corrupt-storage + sentinel vault + quota** (code-verified; sentinel
    half device-verified): unreadable localStorage blob is preserved under
    `…_corrupt_<ts>` before demo fallback; `ganesh_primary_vault` cleared
    when URL+key empty (device-verified: Settings field now shows the
    "Private Sync Vault ID (required)" placeholder and exports contain
    `supabaseUserId: ''`); save-quota failure now toasts once.
14. `allowBackup="false"` (merged manifest verified). Unused direct dep
    `webview_flutter_android` demoted to transitive. `dart format` applied.

## Functional verification (device, this pass)
Habit: create (Studio form), complete toggle on/off (XP 210→220→210
symmetric — task completion XP also observed +10), Pause→Resume, Edit
(rename path via modal incl. reminder-time picker 19:03→19:20),
Delete+confirm, search empty-state ("No habits match…") + clear.
Task: add via inline composer, complete (leaves Today, XP+10), edit title
X→Y, delete (+Undo bar shown, not tapped), overflow menu, Layout
(List/Table switch, Completed-tasks toggle), Tasks drawer, Search
("No matching commands or tasks"), CSV export file verified.
Journal: mood default, type+Save (+10 XP toast, entry listed), delete.
Focus: custom 3s timer set/start/complete (+native notification above).
Settings: theme dark↔light (screenshots), notifications toggle→permission
callback ("Scheduled Habit Reminders Enabled!"), Privacy modal open +
Back-close, Supabase section renders with empty vault placeholder.
Navigation: Home/Habits/Tasks/More→Calendar/Analytics/Journal/Focus/
Settings all rendered; system Back cases (modal, tasks edit modal,
overflow popover, keyboard, tabs, root-exit) verified earlier + re-spot-checked.
Invalid/edge: empty-state searches, toggle off/on restoring XP, rename,
time-picker wrap (59→03 next hour), import of own export.

## Compatibility (actual, not claimed-universal)
Tested on: 1 physical device — motorola edge 50 fusion, Android 16
(API 36), 1080×2400 @400dpi. Simulated on that device: landscape
(sidebar layout, no overlap), font-scale 1.3 (no clipping observed),
window 720×1600 (layout adapts, header wraps, no horizontal overflow).
All display settings restored afterwards (font_scale=1.0,
accelerometer_rotation=1/user_rotation=0, wm size reset to 1080×2400).
NOT tested: other Android versions (declared support = minSdk 24 /
Android 7.0+, targetSdk 36 — only API 36 exercised), tablets/foldables,
other OEM skins, notch variants (device has punch-hole; edge-to-edge
(SafeArea) present in screenshots without overlap).

## Performance (measured, debug build, this device)
- Cold start `am start -W` TotalTime: 2143 / 2029 / 2159 ms (≈2.1 s to
  first frame incl. splash; WebView page interactive a few seconds later).
  Release-build timing not measured (see install note above).
- Frames (gfxinfo, Habit Studio scrolling + nav): window A 1273 frames,
  0.24% janky, 50th/90th/95th = 5 ms, 99th = 15 ms; window B 629 frames,
  0 janky, all percentiles 5 ms. GPU p50–p99 = 2 ms.
- Memory (`dumpsys meminfo`, debug build): TOTAL PSS ≈ 571,217 KB
  (~558 MB), RSS ≈ 718 MB; graphics/gralloc buffers dominate
  (~240 MB estimated, many full-screen surfaces from Flutter+WebView
  triple-buffering) — native heap ≈32 MB, Java heap ≈14 MB. This is a
  debug build; treat as an upper-bound indicator, not a release figure.

## Security audit (results)
- Secrets: none hardcoded (full-repo scan); signing keystore +
  key.properties git-ignored, verified not tracked/staged; release APK
  signed with upload key (SHA-256 `d7a34930…c1f7`), never debug.
- Storage: credentials in Keystore-backed secure storage, stripped from
  localStorage/backups/cloud payloads (export inspected: no key/token
  fields). Habit/task/journal data still plaintext JSON in app-private
  WebView storage (sandboxed; `allowBackup=false` now prevents cloud
  backup extraction). No encryption-at-rest for the state blob — residual
  risk accepted/documented (requires rooted-device threat model).
- Network: all remote endpoints HTTPS/WSS (Supabase/Todoist user-configured
  only); UI fully offline; cleartext not enabled.
- Permissions: INTERNET, POST_NOTIFICATIONS (runtime, toggle-gated),
  RECEIVE_BOOT_COMPLETED (reschedule), RECORD_AUDIO (runtime,
  dictate-gated, "Only this time" used in test), VIBRATE (plugin).
- Input validation: forms use required/type constraints; HTML escaping
  (escapeHTML/escapeAttr) across templates spot-checked; invalid backup
  JSON rejected with toast; invalid reminder times rejected by parser.
- Privacy: in-app policy + `PRIVACY_POLICY.md` + `DATA_SAFETY.md`
  (answers mapped to actual behaviour incl. RECORD_AUDIO processing).
  Still required from owner: host the policy URL + contact email.

## Blocked / not executed (explicit)
- CSV-import file *selection* completion (picker-open proven via JSON;
  same Dart/JS routing) — not driven to completion.
- Voice transcription with real speech (no human voice via adb).
- Erase-all-data tap-through (would destroy the real install's data;
  code-verified only).
- Small-window screenshot first attempt (phone locked by user mid-test);
  succeeded on retry (above). Launcher-icon *drawer* visual (splash +
  aapt evidence instead; custom launcher drawer didn't open via swipe).
- Release-signed install on device + release timings/memory (would
  require uninstalling the debug build and losing on-device data).
- Multi-device / older-Android matrix (no such devices available).
- Play Console submission steps (hosting policy URL, listing, rating,
  Data Safety form entry, closed-track testing) — owner actions.

## Release readiness
**Code/build side: ready.** Signed AAB/APK built and verified;
16 findings fixed; critical paths (notifications, exports, imports,
persistence, back handling) device-verified on the debug build of the
same code. **Not yet submitted:** owner must (1) back up
`android/key.properties` + `android/app/upload-keystore.jks`,
(2) host `PRIVACY_POLICY.md` + add contact email, (3) complete Play
Console listing/Data Safety (answers in `DATA_SAFETY.md`), content
rating, screenshots (capture from the tested device), and run a closed
track — then production. Residual risks: single-device testing,
release-size/memory not measured on-device, journal/XP state on the test
phone now differs by test artifacts (+10 XP from a deleted journal entry,
+10 XP from a deleted completed task net +10 after import restore…
final XP 220; test exports remain in `Downloads/HabitFlow/`).

## Test data effects on the device (transparency)
AuditHabitX created→reminder-tested→deleted (pending alarm cancelled;
posted notification left in shade). AuditTaskX added→completed→renamed→
deleted (+10 XP retained). AuditEntryXYZ journal saved (+10 XP) then
deleted via the new button (XP retained). Backup re-imported (restored
snapshot: XP back to 210 at that point, completed "Go" task restored).
Notifications re-enabled after import (user's prior preference), theme
restored to Light, display settings restored. Final XP 220.
Files left in `/sdcard/Download/HabitFlow/`: backup JSON, PDF report,
tasks CSV (all valid exports of the user's own data).
