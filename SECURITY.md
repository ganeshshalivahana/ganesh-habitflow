# HabitFlow — Security Notes

Scope: this repo is a local-first Android app (Flutter shell + bundled
WebView page). There is **no backend, no user accounts, no passwords, and
no admin routes in this codebase**. The only remote services are optional,
user-configured ones: the user's own Supabase project (sync) and the
Todoist API (import). See `AUDIT_REPORT.md` for the full audit.

## Credential handling
- No secrets are committed to git (verified: worktree + full history scan;
  signing keystore/`key.properties` are git-ignored and were never tracked).
- Supabase anon key + vault ID and the Todoist token are stored only in
  Android Keystore-backed secure storage (`flutter_secure_storage`),
  stripped from localStorage, backups/exports, and cloud payloads.
- The Sync Vault ID is a bearer secret: anyone with your Supabase URL +
  anon key + vault ID can read/write that one vault row. The app now
  requires a *new* vault ID to be ≥12 chars and rejects the old shared
  default. Treat it like a password; never reuse it anywhere else.
- **Never** put a Supabase `service_role` key in this app — it bypasses
  Row Level Security entirely. Only the anon (public) key, protected by RLS.

## Supabase hardening (in your Supabase dashboard)
1. Enable Row Level Security on `public.habitflow_state` with a policy
   restricting rows to your vault id (SQL shown in Settings).
2. Keep the vault id long/random (12+ chars, ideally a UUID).
3. In Auth settings, disable public sign-ups if you ever add Auth;
   rotate the anon key if you suspect it leaked (it is public-by-design,
   so rotation here means rotating the vault id too).
4. Rate limiting / quotas are enforced by Supabase per-project; there is
   no server code in this repo to rate-limit. For a future multi-user
   launch, migrate to Supabase Auth + per-user RLS (`auth.uid() = user_id`)
   instead of a shared vault secret — that is a product/backend project,
   not a client patch.

## Web deployment (only if you also host index.html as a website/PWA)
The app page already sends a CSP via `<meta http-equiv>`. If you serve it
over HTTPS, also send these response headers (example for Netlify-style
`_headers`, adapt filenames/paths to your host):

```
/*
  X-Content-Type-Options: nosniff
  X-Frame-Options: DENY
  Referrer-Policy: no-referrer
  Permissions-Policy: camera=(), geolocation=(), microphone=(self)
  Strict-Transport-Security: max-age=31536000; includeSubDomains
  Content-Security-Policy: default-src 'self'; script-src 'self' 'unsafe-inline' 'unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' https://*.supabase.co wss://*.supabase.co https://api.todoist.com; worker-src 'self' blob:; frame-src 'self' blob: data:; object-src 'none'; base-uri 'self'; form-action 'self'
```

Notes: `'unsafe-inline'` is currently required by the app's inline event
handlers and `'unsafe-eval'` by the bundled Tailwind browser build.
Removing them requires refactoring (CSP nonces + no inline handlers) —
tracked as future hardening, not a silent promise. CORS for the hosted
page is whatever your host/Supabase project allows; the Android app talks
to Supabase/Todoist over HTTPS from its WebView origin and those services
enforce their own CORS/auth.

## Android specifics
- `allowBackup="false"`: app data (incl. WebView localStorage) is excluded
  from Android cloud backup/extraction.
- WebView hardening: file/content access disabled, mixed content never
  allowed, Safe Browsing default on, DOM storage on (needed for local data).
- Exported components: only the launcher activity is exported;
  notification receivers are `exported=false`.
- Permissions: INTERNET, POST_NOTIFICATIONS (runtime, toggle-gated),
  RECEIVE_BOOT_COMPLETED (reschedule reminders), RECORD_AUDIO (runtime,
  dictate-gated), VIBRATE (plugin).
- Release builds are signed with the upload keystore (never debug) and are
  not debuggable. **Back up `android/key.properties` and
  `android/app/upload-keystore.jks` outside git** — losing them means you
  can never update the Play listing.

## Input handling in the web app
- All user/remote text rendered into HTML goes through `escapeHTML`;
  attribute values through `escapeAttr`; ids interpolated into inline
  handlers through `jsArg`. Toasts are escaped; CSV exports neutralize
  spreadsheet formula injection (leading `= + - @`).
- Data crossing trust boundaries (localStorage load, backup-file import,
  Supabase pull/realtime) is shape-validated and sanitized
  (`isValidStateShape`/`sanitizeImportedData`: collection caps, project
  color whitelist). Malformed cloud payloads are ignored without
  overwriting local data; corrupt local state is preserved under a
  `_corrupt_<timestamp>` key instead of being silently overwritten.
- Residual risk: habit/task/journal contents are stored unencrypted in
  app-private WebView storage (protected by the Android sandbox, not
  against a rooted device). Credentials are the only Keystore-protected data.
