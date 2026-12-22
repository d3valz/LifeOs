# Decision register
Status: confirmed unless explicitly marked proposed. User preferences override proposed defaults.

## Confirmed
- Warm dark orange reference direction; four primary tabs; personal Android app for HONOR X7c, offline first.
- Daily progress based on completed / assigned tasks, variable number, daily reset and selective carryover with manual recovery.
- Phase 3 refinement supersedes the original Planner task layout. Home manages daily tasks and collapsible Weekly Objectives immediately below Today’s Main Tasks. Weekly progress, Add Weekly Objective and history remain available when collapsed.
- Weekly periods run Monday 00:00 local through Sunday. Keep selective recovery, optional repeats, original records, independent totals and actual-time ledger semantics.
- Planner is event-only. Include an interactive calendar, event agenda, upcoming pins and a color-coded event list sorted by scheduled date descending. Home retains only the nearest upcoming pin after Weekly Objectives.
- Finance manual adjustments AND transaction logging, simple balances and transactions (no general budgets), partial/full pending receipts with descriptions, available/pending summaries on Home.
- Later extension: ₱300 expected on Monday, Tuesday, Wednesday, Friday, varies based on holidays, suspension, events; savings goals and spending/saving percentage. Supersedes earlier exclusion of savings goals, not exclusion of full monthly budgeting.
- Vault connected to all dashboards with GitHub-inspired heatmap for completed goals; timestamp is actual completion click. Recheck/undo must not inflate counts.

## Proposed / not explicitly confirmed
| Decision | Suggested default | Handling |
|---|---|---|
| Default savings split | User last demo slider 50/50; earlier example 60 spending / 40 saving | Do not treat demo as commitment; ask user on first setup; no prespecified default silently applied |
| Savings funding | Virtual reserves by account; explicitly confirm contributions | Recommended to prevent double count; confirm auto-allocation preference |
| Allowance exceptions | Manual per-date override with optional reason; no automatic school holiday feed | User can configure schedule and actual amounts; no inference |
| Vault collections | Notes, journal, documents, ideas, bookmarks, private | Retain as proposed module scope; build only approved items after activity archive |
| Activity counting | One count per meaningful completion; thresholds 0,1–2,3–4,5–6,7+ | Proposed; adjustable later |
| Additional analytics | Annual/monthly review, time-of-day, streaks, historical finance chart, milestone attachments | Phased; not required for initial MVP |
| Optional modules | Habits, wellness, long-term goals outside savings, focus timer, project workspaces, global quick add/search, widgets, OCR, share menu | Future phases, require approval; do not create placeholder tabs |
| Private storage & backup | Keystore-backed encryption, biometric/secure credential, protected search, encrypted export | Security requires explicit implementation/testing; no password manager |

## Technical defaults inherited from our discussions
Equal task weighting, nearest whole percentage, zero-task day displayed as 0% but distinguish no assigned tasks in history; preserve historical snapshots and actual timestamps; Monday-start week; centavos; atomic updates, no negative balances through normal expenses/transfers; no fictional opening balances. These are sensible implementation defaults, not user-specific financial advice.
## Phase 5 — December 21, 2026

Follow-up in life_database.dart, finance school models, operations, forms, savings page and migration tests. Schema 7 adds optional description and emoji icon to existing goals. Display whole progress percent. Preserve receipt split snapshots and revoke achievement below target until funded again. Check goal display on upgrade.

Verified with dart format lib test, flutter --no-version-check analyze --no-pub (clean), flutter --no-version-check test --no-pub (39 passed), flutter --no-version-check build apk --debug --no-pub (built). Device verification pending.

## Phase 6 — December 21, 2026

Schema 8 adds vault_items with managed attachment bytes and unique personal milestone title per day. Router, vault/archive.dart, MainActivity and archive_test cover annual activity, filters, monthly browser, statistics, source details and milestone confirmation. Keep original offset and single-count linked achievements. Test Android picker (8 MiB limit) on device.

Verified with dart format lib test, flutter --no-version-check analyze --no-pub (clean), flutter --no-version-check test --no-pub (41 passed), flutter --no-version-check build apk --debug --no-pub (built). Device verification pending.

## Phase 7 — December 21, 2026

Schema 9 links receipts and task conversions. vault/collections.dart, archive.dart, MainActivity, life_database.dart and collections_test.dart add searchable local collections with pins, soft deletion, managed copies and explicit conversions. One file per item up to 8 MiB. PDF preview is first page, text preview up to 12000 bytes. Notes autosave after a second. Trash retained until restored. Journal activity defaults off. Check picker and external browser on Android.

Verified with dart format lib test, flutter --no-version-check analyze --no-pub (clean), flutter --no-version-check test --no-pub (43 passed), flutter --no-version-check build apk --debug --no-pub (built). Device verification pending.

## Phase 8 — December 21, 2026

No schema change beyond v9. Added schema snapshots v7–9, settings/preferences.dart, backup.dart, display_name.dart updates, main.dart reminder synchronization, Vault accessibility and refresh updates, Android manifest, MainActivity, Reminders.kt, Portable.java, backup_test.dart and test/native/PortableTest.java.

Local reminders are opt-in, generic and inexact. Use scheduled times or 09:00, payments on expected date at 09:00, allowance at 16:00 for a rolling 366 days. Coincident reminders combine. Rebuild on edits and resume. Cache times only and reschedule after reboot or timezone change. Journal logging is optional for first saves only. Screen capture protection requested globally via FLAG_SECURE. No verified biometric or credential lock, inactivity lock, protected collections or encrypted local store. These remain unavailable. Do not enter secrets.

Backups are schema 9 logical snapshots including managed bytes, preferences and trash. Export requires a repeated passphrase, Android 8+, AES-256-GCM and PBKDF2-HMAC-SHA256 with 600000 iterations and fresh salt. Version and authentication checked before staging in an isolated database. Foreign keys, SQLite integrity and finance replay checked. Replacement requires explicit confirmation and a transaction. Limit 16 MiB encoded snapshot, including base64 expansion. Larger archives require future streaming support. Use trusted backups only. Never tested replacement on personal data.

Additional verification used Android Studio JBR javac -d build/native android/app/src/main/kotlin/com/example/life_os/Portable.java test/native/PortableTest.java and java -cp build/native com.example.life_os.PortableTest. Round-trip, randomness, altered bytes and wrong password checks passed on desktop. Upgrade v6/v7/v8 tests verified reserves and achievement transfer. No device install. Next use isolated Android test installs to check permission denial, scheduling, file import, PDF preview, backup export and cross-install restore including failure and cancellation, lock screen and recent-app behavior. Do not rely on backups as the only copy until device verified. No Phase 9 or 10 work.

Verified with dart format lib test, flutter --no-version-check analyze --no-pub (clean), flutter --no-version-check test --no-pub (48 passed), flutter --no-version-check build apk --debug --no-pub (built). Device verification pending.

## Phase 8 follow-up — screenshot protection
User approved optional screenshot protection, off by default including upgrades. MainActivity.kt protects startup until life_database.dart reads the Drift preferences table. Settings/preferences.dart applies changes immediately and rolls back failed updates. No migration. test/screen_protection_test.dart covers initial value, restart, failure and disabling. dart format lib test completed, flutter --no-version-check analyze --no-pub clean, flutter --no-version-check test --no-pub 49 passed, flutter --no-version-check build apk --debug --no-pub succeeded. ADB install -r and launch succeeded on HONOR X7c. Next manually check screenshots with the toggle off and on. No redesign started.
## Phase 9 — December 21, 2026

The supplied redesign and written requirements supersede the warm orange palette and oversized annual heatmap. Use the Phase 9 design system and native Flutter widgets with system sans. Preserve the four tab positions, privacy defaults and finance semantics. Task and weekly categories remain optional. Events use the same optional labels with an independent color override and stable automatic accent. Schema 10 preserves unset values on upgrade. No backfill of historical activity. Monthly archive views derive from the existing ledger. Private remains unavailable pending verified protection. Stop at visual review.

## v1.1 post-installation refinements · December 21, 2026

Same-day task deletions revoke provisional contributions. Keep legitimate prior days intact. Unwanted historical entries require individual confirmation. Cash is the initial receipt destination when available. Use explicit percentage choice and an applied slider update. Select outstanding purchases by default, persist scenarios and reopen reversed payments. Reject allocations beyond goal capacity instead of silently reducing them.