# HabitFlow — Security Audit (2026-12-11)

Scope note: this codebase is a local-first Android app (Flutter shell +
bundled WebView page). There is **no backend server, no accounts/passwords,
no admin routes in this repo**. Authentication/RBAC therefore reduce to
the one credential system that exists — the optional Supabase sync
credentials — which was hardened below. Anything requiring a server
(Supabase Auth migration, server rate limiting) is documented as owner/
backend work, not faked in client code.

## 1. Secrets & environment — PASS (with one hygiene note)
- Scans: worktree regex (JWT `eyJ…`, service-role, private keys, AKIA,
  `ghp_`, `sk_live`, AIza), assignment scan (`api_key|secret|password|token = "…"`),
  git history pickaxe (`-S eyJ`, `-G service-role|PRIVATE KEY|AKIA|ghp_`).
  **No hardcoded production secrets found.** (Pickaxe hits were binary
  icon bytes, verified no credential material.)
- No `.env` files exist; `git ls-files` shows no tracked
  `key.properties`/`*.jks`/`.env`/IDE files; `git check-ignore` confirms
  `android/key.properties` + `android/app/upload-keystore.jks` are ignored
  and were **never committed** (repo created after they were generated).
- Hygiene note (owner action): the pre-audit backup zip in
  `%TEMP%\opencode\habitflow-backup-2026-12-11.zip` contains copies of the
  keystore + properties. Move it to your secure backup location or delete
  it after copying — do not store it in a synced/shared temp folder.

## 2. Authentication & access control
- No login, passwords, sessions, or admin surface exist to protect; the
  Android side exports only the launcher activity (notification receivers
  are `exported=false`); no deep links.
- The real credential boundary is Supabase sync: project URL + anon key +
  vault ID. Findings & fixes:
  - **Shared/guessable default vault id** (`ganesh_primary_vault`) was
    prefilled from legacy state. Fixed: cleared when sync was never
    configured; a *new* vault id must now be ≥12 chars and cannot be the
    old default (device-verified rejection toast). Re-saving an existing
    id still works, so current syncs aren't bricked.
  - Credentials live in Keystore-backed secure storage, are stripped from
    localStorage state, exports, and cloud payloads, and remote payloads
    cannot overwrite URL/key/vault (forced from local config on merge).
  - Residual (owner/backend): vault-id-as-secret is inherently a shared
    bearer secret. The production-grade fix is Supabase Auth + per-user
    RLS (`auth.uid()`), which needs your Supabase project — see SECURITY.md.
- Password hashing: N/A — the app stores no passwords.

## 3. Input & API protection / XSS
The web app is already disciplined (`escapeHTML` ×139, `escapeAttr`,
`jsArg`, escaped toasts, `textContent` assignments). Systematic scans
(330 interpolations triaged; 62 inline-handler id interpolations found)
produced these fixes:
- **62 id interpolations inside `on*` handlers** were unescaped
  (`'${h.id}'` etc.). Ids are internally generated, but a crafted backup
  file or cloud payload could inject quotes/script. All now go through
  the existing `jsArg()` helper (scripted transform + manual fix of two
  nested-template sites the transform can't see). `data-drag`/`data-tid`
  ids now `escapeAttr`. Re-scan: 0 remaining (3 false positives reviewed).
- **Untrusted-data ingestion** (localStorage load, backup import,
  Supabase pull + realtime): added `isValidStateShape` validation and
  `sanitizeImportedData` (collection caps 500/5000/1000/200 as a
  storage-DoS guard; project-color whitelist `#[0-9a-f]{6}` closing
  style-attribute breakout via crafted `project.color`). Malformed cloud
  payloads are ignored without overwriting local data; corrupt local
  blobs are preserved under a `_corrupt_<ts>` key; backup import caps
  file size at 5 MB.
- **CSV formula injection**: both CSV exporters now prefix leading
  `= + - @ \t \r` cells with `'`.
- **Rate limiting**: no server endpoints in this repo. Client-side abuse
  surface is local double-submit, which the forms already tolerate
  (verify-via-empty-after-submit). Server-side limits live in Supabase
  project settings (owner) — documented, not client-fakeable.
- API calls: only HTTPS/WSS to `*.supabase.co` and `api.todoist.com`;
  errors surface as toasts/pill states, never stack traces to UI.

## 4. Configuration & headers
- **CSP added** via `<meta http-equiv>` (restricts connect-src to
  Supabase/Todoist, object-src none, base-uri/form-action self).
  `'unsafe-inline'`/`'unsafe-eval'` remain required by the bundled
  Tailwind browser build + inline handlers — documented in SECURITY.md
  with the path to tighten later. Device-verified: app renders/styled
  identically, zero CSP violations in logcat.
- **WebView hardening** (Dart): `setAllowFileAccess(false)`,
  `setAllowContentAccess(false)`, mixed-content `neverAllow`
  (asset-loader origin is unaffected — launch verified on device).
- CORS: no server in repo; WebView origin serves local assets same-origin.
  For optional web hosting, `_headers` (repo root) + SECURITY.md provide
  response-header snippets (nosniff, frame deny, referrer, permissions,
  HSTS, CSP).
- Android: `allowBackup=false`, no cleartext (targetSdk 36 default),
  release not debuggable, merged-manifest permissions verified by aapt.

## 5. Database & dependencies
- No database engine in the app. Local state = WebView localStorage JSON
  (app-private sandbox; credentials separately Keystore-protected).
  Supabase access is anon-key + RLS (SQL in Settings); see §2 residual.
- `flutter pub upgrade` applied (8 transitive minors within constraints:
  code_assets, hooks, meta, objective_c, petitparser, record_use,
  vector_math, xml). Direct deps all current; remaining "available"
  majors are constraint-locked (need deliberate major bumps — not forced).
  No unused direct dependencies (all imported; `webview_flutter_android`
  re-added as direct because the hardening code uses it).
- No dead files: assets/vendor/sw/manifest/icons all referenced;
  duplicate `lib/lib/main.dart` was removed in an earlier pass.

## Verification executed
`flutter analyze` clean · `flutter test` 4/4 (incl. new parser tests) ·
debug+release builds · apksigner/aapt on final AAB/APK · on-device:
launch under CSP+hardening (styled, console clean), vault-rejection
toast, plus all prior functional/notification/export/import tests still
passing on the pre-CSP build of identical logic. Release APK/AAB rebuilt
with all security fixes and signature-verified.

## Residual risks (accepted, documented)
1. Vault-secret sync model (vs. per-user Auth) — backend migration.
2. CSP `unsafe-inline`/`unsafe-eval` until handlers/Tailwind are refactored.
3. Plaintext local state blob (sandbox-protected; rooted-device threat model).
4. Backup zip in %TEMP% contains signing secrets — owner to relocate/delete.
5. Single-device testing; no external pen-test performed.
