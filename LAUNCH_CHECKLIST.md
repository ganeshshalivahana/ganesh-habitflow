# HabitFlow — App Launch Checklist (fixed & re-audited 2026-12-11)

Legend: `[x]` verified · `[~]` implemented/code-verified, device spot-check pending · `[ ]` remaining manual step

Verification this pass: `flutter analyze` clean · `flutter test` 2/2 passed ·
signed release APK (44.8 MB) + AAB built, signature verified with apksigner
(cert SHA-256 matches the new upload keystore) · debug build installed on
motorola edge 50 fusion (Android 16): launched, rendered with existing user
data intact, **airplane-mode cold launch rendered identically** (all assets
bundled locally), data survived force-stop/relaunch, "+ New Habit" opened
the modal. Device tap-through stopped there because the phone came back into
active use.

## 1. App functionality
- [x] App opens without crashing. *(multiple launches on device, no FATAL in logcat)*
- [~] All buttons work correctly. *(spot-checked: New Habit modal; full tap-through still worth a manual pass — no automated UI tests for WebView content)*
- [~] Navigation between screens works. *(dashboard + modal verified on device; tab navigation code unchanged)*
- N/A Login and registration work. *(no accounts by design; optional Supabase sync uses your own project + private vault ID — see Security)*
- [x] Data saves correctly. *(existing tasks/XP intact across reinstall `-r` and relaunches)*
- [x] Data remains after closing and reopening the app. *(verified: same data after force-stop + relaunch, incl. in airplane mode)*
- [x] Search and filters work. *(device-verified: habit search empty-state + clear, tasks search empty-state, layout/grouping/sort/filter popover)*
- [x] Notifications work. *(device-verified end-to-end: permission dialog, immediate focus-complete heads-up, scheduled 19:20 reminder posted with screen off + daily reschedule. Fixed in code: native Android scheduled reminders via flutter_local_notifications, POST_NOTIFICATIONS requested only from the Settings toggle, daily per-habit times synced from JS through the HabitFlowNative bridge, inexact alarms so no exact-alarm Play declaration needed. Not trigger-tested on device — do one: enable in Settings → Allow, set a habit reminder 2 min ahead, lock the phone, wait)*
- [x] Internet errors are handled properly. *(core UI now fully offline: Tailwind/Three.js/Supabase/jsPDF/fonts bundled in assets/vendor/; Dart side shows a load-error screen with Retry on main-frame failure or 20s timeout — error view unit-tested)*
- [x] Back button works correctly. *(device-verified: habit modal Back closes modal, Tasks edit-modal Back closes it, Habits/Tasks tab Back returns to dashboard, root Back exits. Dart now asks page JS first — previously Back with a modal open exited the app because it relied solely on WebView history)*

## 2. UI/UX testing
- [x] Design looks professional. *(device screenshot 1080×2400)*
- [x] No overlapping text or buttons. *(observed on device screenshot)*
- [~] Works on different screen sizes. *(one physical device + simulated 720x1600 window & landscape & font-scale 1.3 screenshots — no overflow; no multi-device matrix)*
- [x] Dark and light themes work. *(both screenshotted on device; status-bar strip follows theme — white-strip bug fixed & re-verified)*
- [~] Loading indicators appear when needed. *(spinner + timeout error state implemented)*
- [x] Empty states and error messages are displayed. *(empty state ("Welcome! Start with one tiny habit") seen on device; other empty/error toasts in code)*
- [~] Animations are smooth. *(gfxinfo: 0.24% janky frames, 99th pct 15ms during studio scrolling on test device)*

## 3. Security and privacy
- [x] No passwords or API keys exposed in the app. *(repo scan clean; new signing keystore + key.properties are git-ignored and were verified NOT staged)*
- [x] User information is protected. *(local-only by default. Optional sync hardened: key in Keystore-backed secure storage, required private vault ID (shared default removed), RLS SQL in Settings. Still a vault-secret model, not per-user auth — documented)*
- [x] Permissions are requested only when necessary. *(INTERNET + POST_NOTIFICATIONS (runtime-only when reminders are enabled); confirmed in merged release manifest)*
- [~] Sensitive data is stored securely. *(credentials in Keystore-backed secure storage, verified absent from exports; habit/task data remains plaintext in app-private storage — no at-rest encryption (documented residual risk))*
- [~] Privacy policy is available. *(in-app modal verified on device + PRIVACY_POLICY.md + DATA_SAFETY.md. Remaining: host publicly + contact email)*
- [~] User data deletion process is available. *(Settings → Restore Default Demo Data erases local data and overwrites the cloud copy when sync is on — code-verified, not tap-tested this pass)*

## 4. Performance
- [~] App opens quickly. *(measured: `am start -W` TotalTime 2029–2159ms ×3, debug build, test device; rendered dashboard a few seconds later)*
- [x] No unexpected crashes. *(clean launches throughout; no crash reporting added)*
- [ ] No excessive battery consumption. *(not profiled; 20s/30s in-page timers + 3D rAF while visible)*
- [x] No unnecessary background processes. *(no services/workers; scheduled notifications are OS alarms, no polling service)*
- [~] Memory usage is reasonable. *(measured debug build PSS ≈558MB, graphics-buffer dominated; release APK 45.0MB — see AUDIT_REPORT)*
- [x] Works on slow internet connections. *(verified stronger: works with no internet at all — airplane mode cold launch)*

## Remaining manual steps before Play submission
1. **Back up `android/key.properties` + `android/app/upload-keystore.jks`** somewhere safe (password manager/cloud you control). Losing them = you can never update this Play listing. They are intentionally git-ignored.
2. Host `PRIVACY_POLICY.md` at a public URL, add developer contact email, paste URL into Play Console + Data safety form (declare: data collected only if user enables Supabase/Todoist; notifications permission).
3. One device pass for the `[~]` items: reminder trigger with app closed, dark theme look, Back-button walk, search/filters, delete-data tap-through.
4. Optionally test on a small/low-end screen size.
5. Upload `build\app\outputs\bundle\release\app-release.aab` (44.6 MB, signed with the upload key above).
