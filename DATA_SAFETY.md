# HabitFlow — Play Data Safety answers (based on actual behaviour, 2026-12-11)

Use these answers in Play Console → Data safety. Anything marked
"only if the user enables…" is off by default and user-initiated.

## Does the app collect or share any user data?
- **Shared with third parties by the developer: No** (the app has no
  analytics/ads SDKs and no developer backend).
- **Collected off-device only under user-controlled optional features:**
  - Supabase sync (off by default): if the user enters their own Supabase
    project URL + anon key + vault ID, the app sends the user's HabitFlow
    state (habits, tasks, journal, profile name) to **that user's own**
    Supabase project over HTTPS. Data is encrypted in transit.
  - Todoist import (off by default): if the user pastes a Todoist token,
    the app sends the token to Todoist's API over HTTPS to fetch projects/tasks.
  - Voice dictation (off by default): if the user taps Voice Dictate, audio
    is sent to the device's speech-recognition service (Android/Google) to
    produce text. The app does not store the audio.

## Data types (when the optional features above are used)
| Data type | Collected | Sent off device | Purpose | Encrypted in transit |
|---|---|---|---|---|
| Personal info → Name (display name in profile) | Only if user enables Supabase sync | To user's own Supabase project | App functionality (sync) | Yes (HTTPS/WSS) |
| App activity (habits, tasks, journal entries, focus log) | Only if user enables Supabase sync | To user's own Supabase project | App functionality (sync) | Yes |
| API credentials the user enters (Supabase anon key, Todoist token, vault ID) | Yes, entered by user | Anon key/token sent only to the respective service the user configured; stored on-device in Keystore-backed secure storage | App functionality | Yes |
| Voice audio (only while dictating) | Only if user taps Voice Dictate | To device speech-recognition service | Voice-to-text transcription | Yes (service-dependent) |
| Device or other IDs | No | — | — | — |
| Location, contacts, photos, financial, health | No | — | — | — |

## Security practices declarations
- Data is encrypted in transit: **Yes** (all network calls are HTTPS/WSS;
  the app UI itself is fully local/offline).
- Users can request data deletion: **Yes** — in-app Settings → "Restore
  Default Demo Data" erases local data and overwrites the cloud copy when
  sync is on; uninstalling removes local data; cloud copies in the user's
  own Supabase/Todoist accounts are deleted by the user in those services.
- `android:allowBackup="false"` — app data is excluded from Android cloud backup.
- Independent security review: No (self-audited 2026-12-11, see AUDIT_REPORT.md).

## Permissions in the manifest (for the permissions declaration)
- `INTERNET` — optional sync/import features only.
- `POST_NOTIFICATIONS` — runtime-requested only when reminders are enabled.
- `RECEIVE_BOOT_COMPLETED` — reschedule reminders after reboot (plugin requirement).
- `RECORD_AUDIO` — runtime-requested only when Voice Dictate is tapped.
- `VIBRATE` — contributed by the notifications plugin (notification vibration).

## Target audience / content rating notes
- General audience productivity app; no user-generated content is published
  or shared publicly; no ads, no in-app purchases (current build), no
  accounts created by the developer.
