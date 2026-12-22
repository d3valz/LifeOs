# LifeOS development progress

## Phase 1 · 2026-12-21 · ready for review

The starting point was the counter app with material_ui 1.14.0, Dart constraint ^3.14.3, Flutter stable 3.50.3 and Dart 3.14.3. The SDK cache version file and dart --version supplied the versions. No root AGENTS.md. Git reports the project as untracked under the user profile repository. No staging or commit.

### Changes and decisions

- pubspec.yaml and pubspec.lock resolve flutter_riverpod 3.5.0, go_router 18.2.1, drift 2.36.0 and sqlite3 3.9.3.
- lib/main.dart, lib/app/{router,theme}.dart and lib/features/dashboard/presentation/dashboard.dart replace the counter with four persistent branches, a secondary Settings page and accessible empty states. System sans, warm dark tokens and safe areas. No sample records or enabled privacy features.
- lib/core/clock.dart supplies a replaceable device clock. lib/core/db/life_database.dart opens one background Drift database, enables foreign keys and rejects unknown schema changes. docs/development/schema/v1.sql records the empty version. Add tables, migration and schema snapshot together in Phase 2. Capture device time once at confirmation, store UTC plus civil date and offset, and write source and activity in one transaction. Finance remains deferred with integer centavos and atomic ledger operations.
- android/app/src/main/AndroidManifest.xml sets LifeOS and disables cloud backup. android/app/src/main/kotlin/com/example/life_os/MainActivity.kt supplies the no-backup database path. App ID remains com.example.life_os. Storage is Android-only and unencrypted. No Private feature.
- test/storage_test.dart and test/widget_test.dart cover clock injection, SQLite reopen with a test-only record, foreign keys, tabs, Settings/back, keyboard inset, tap sizes and labels at 320 × 600 with 100% and 200% text.

### Verification from the project root

The standard Flutter launcher waited on an existing startup lock. The original flutter --version and flutter test --no-pub checks stalled. For the completed checks the process environment used the installed cache with these PowerShell settings. No permanent environment change.

```powershell
$env:Path='C:/Users/Personal/Extensions/flutter/bin;'+$env:Path
$env:ANDROID_HOME='C:/Users/Personal/Downloads/AndroidSDK'
$env:FLUTTER_ALREADY_LOCKED='true'
flutter --no-version-check test --no-pub
dart pub add flutter_riverpod go_router drift drift_flutter
flutter --no-version-check pub remove drift_flutter --offline
flutter --no-version-check pub get --offline
dart fix --apply --code=curly_braces_in_flow_control_structures lib/core/db/life_database.dart
dart format lib test
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub
flutter --no-version-check build apk --debug --no-pub
```

- Original counter test passed before replacing the entry point and test. An intermediate Flutter plugin refresh needed Windows symlinks and android/gradlew.bat assembleDebug --offline failed for JNI Android platform 35. Switched to Drift NativeDatabase and removed drift_flutter. Final offline resolution passed without installing SDK components.
- Fixed a test semantics handle cleanup and one braces lint. Final format checked eight files unchanged, analyzer found no issues, four tests passed and debug APK built at build/app/outputs/flutter-apk/app-debug.apk.

### Android smoke test

HONOR ALT-LX2, API 34. Both ADB connections reported the same device identity. The following commands used the selected transport via adb -s $device. Coordinates came from LifeOS accessibility bounds after checking foreground focus.

```powershell
adb -s $device install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s $device shell am start -W -n com.example.life_os/.MainActivity
adb -s $device shell run-as com.example.life_os ls no_backup/life_os.sqlite
adb -s $device exec-out uiautomator dump /dev/tty
adb -s $device shell dumpsys window
adb -s $device shell input tap $x $y
```

Install and launch passed. The initial check did not see the UI or database. Once foregrounded, the database existed and live UI checks confirmed Planner → Agenda, Tracker → Finances, Vault → Life Archive, Home → Today, Settings → Preferences and Back → Today.

Stopped after Phase 1. Next test is cold launch in airplane mode after device restart. Physical keyboard, process death during writes, TalkBack, schema upgrade with real feature records and release signing remain untested. Start Phase 2 only after review. No pending preferences applied.

## Phase 2 · 2026-12-21 · Daily Dashboard

Home now shows a local greeting and date, animated daily progress, equal task weights and a Monday–Sunday strip. A dot represents no assignments, 0% represents assigned work with no completions and a dash marks a future date. Tap a day or open History & plans to browse assigned days, edit upcoming tasks and recover older unfinished tasks. The other tabs retain their Phase 1 screens.

### Changes and decisions

- lib/app/router.dart uses the new Home page in the approved navigation shell. lib/features/home/{home,progress,editor}.dart handle the dashboard, history and task controls. Scheduled time is optional. Notifications and the finance card remain deferred.
- lib/features/home/{state,tasks}.dart use the existing injected clock, Riverpod and Drift. A minute-aligned timer checks local date changes. Startup, resume and mutations reconcile elapsed assigned dates. Dates without assignments have no summary row. Finalized counts stay unchanged. Recovery creates a fresh pending copy linked to its source. An original can be recovered once per target date, even if the copy is later deleted.
- lib/core/db/{life_database,schema}.dart and docs/development/schema/v2.sql add tasks, daily_summaries and activity_records to the same database with an additive v1 migration.
- lib/core/activity/ledger.dart stores the instant captured at the tap as UTC epoch microseconds plus original civil date, device zone name and UTC offset. Dart's zone name may be an abbreviation. Source revision checks and a unique module/entity/occurrence key guard retries. Undo revokes the activity. Recompletion updates that occurrence with the new timestamp. Deleting a completed task preserves its activity as explained in the confirmation dialog.
- test/{home,tasks,storage,widget}_test.dart cover real SQLite migration and reopening, foreground midnight, resume after downtime, leap day, selective recovery, historical totals, CRUD, repeated completion and undo, title edits, atomic rollback, large text, navigation and accessibility. Fixtures stay in tests.
- No dependency, app ID, Android scaffold or Git staging changes in Phase 2.

### Verification

Using the same cached SDK environment recorded under Phase 1, the final commands were

```powershell
dart format lib test
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub test/storage_test.dart test/tasks_test.dart
flutter --no-version-check test --no-pub
flutter --no-version-check build apk --debug --no-pub
adb -s $device install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s $device shell am start -W -n com.example.life_os/.MainActivity
adb -s $device shell run-as com.example.life_os ls no_backup/life_os.sqlite
adb -s $device exec-out uiautomator dump /dev/tty
```

Format checked 17 files unchanged. Analyzer found no issues. Initial focused suite passed 6 tests. Final full suite passed all 10. Debug APK built successfully. Intermediate failures from provider lifecycle API usage, a layout enum import and the simulated app lifecycle sequence were corrected before the final runs.

HONOR ALT-LX2 upgrade installed successfully with existing data retained by the install command. Android reported a cold launch with status OK. The database file was present. Live UI inspection found Today, This week, History & plans, Add task and all four tabs with no storage error. No test tasks entered on the phone.

Stopped at Phase 2 for review. Next manual test is a real overnight rollover and selective recovery on the phone. Physical-device task mutations, reboot, timezone changes and crash recovery were not exercised. Resolve weekly preferences before Phase 3.
### Phase 2 recheck · 2026-12-21

The requested dashboard and ledger were already present. Added test/rollover_test.dart for reopening a file database across New Year after missed days, idempotent finalization, and weekly strip labels and dates. No production changes or reinstall. Only test fixtures were used.

- dart format lib test checked 18 files and formatted the new test.
- flutter --no-version-check analyze --no-pub found no issues.
- flutter --no-version-check test --no-pub passed all 12 tests.
- flutter --no-version-check build apk --debug --no-pub built the debug APK successfully.
- Repeated the ADB database file, launch and UI checks above. The HONOR reported the database present and the activity already running. The phone was asleep. Even after KEYCODE_WAKEUP the UI dump did not expose dashboard labels, so this pass did not independently confirm the earlier visible dashboard check.

Stopped at Phase 2. Next manual check remains physical overnight rollover with selective recovery.
### Phase 2 refinement · personalized greeting

Updated lib/features/home/home.dart, lib/app/router.dart and lib/features/settings/display_name.dart. Settings trims the name and rejects blanks. Denver is the fallback when no name is saved. The existing local minute timer and resume listener refresh the greeting at midnight, noon and 18:00. The header wraps beside Settings and can use extra lines at accessibility sizes.

lib/core/db/{life_database,schema}.dart and docs/development/schema/v3.sql add local preferences. Updated test/{storage,home,widget}_test.dart and added test/greeting_test.dart. The migration test preserved v2 task and activity timestamps and verified a saved name after reopening. The large-text navigation test now scrolls to Today and back.

Final checks passed with dart format lib test, flutter --no-version-check analyze --no-pub (clean), flutter --no-version-check test --no-pub (14 passed) and flutter --no-version-check build apk --debug --no-pub. No device reinstall. Next manual check is editing the display name and reopening Home on the HONOR. No Phase 3 work.
### Phase 3 · Planner and calendar

Confirmed Monday–Sunday weeks, manual selective recovery, optional repeats, and the nearest pin on Home. The four tabs, warm-dark theme and existing application ID remain in place.

- lib/app/router.dart and lib/features/planner/{planner,editor,events,weekly,state,repository}.dart implement month navigation, swipe and Today, accessible day labels, task and event indicators, a long-press shortcut, selected-date agenda, weekly tasks, history and events.
- lib/features/home/{home,editor,tasks}.dart share daily tasks with Planner. Past edits keep finalized plan statistics and late completion uses the actual tap time. Home shows at most one upcoming pin. Events do not affect task totals or activity counts.
- lib/core/db/{life_database,schema}.dart and docs/development/schema/v4.sql add events, weekly_tasks and weekly_summaries in the existing Drift database. No production seeds or new dependencies. Weekly tasks are independent of daily percentages. Completion and undo use the shared activity ledger in the same transaction as the weekly update, using the device timestamp captured before waiting for SQLite.
- Repeats default off. The latest repeating occurrence generates a fresh pending task each Monday, including elapsed weeks after downtime. Disabling repeat or deleting the active occurrence stops future repeats. Recovery creates a pending copy only when the same series has no entry for the current week. Previous weekly counts remain frozen.
- Pin ordering uses local calendar days, with all-day events first and timed events through their scheduled minute. Past events stay in the calendar. Unpinning leaves the event intact. No reminders, finance changes or Vault UI.
- test/{planner_test,planner_widget_test,storage_test,widget_test}.dart cover v3 upgrade and file reopen, year boundaries, leap day, swipe and Today, calendar markers, editing events, date selection, shared Home tasks, weekly rollover and history, duplicate prevention, late completion, activity rollback and nearest pin changes.

Verification used the cached SDK environment recorded above.

```powershell
flutter --no-version-check test --no-pub test/planner_test.dart test/storage_test.dart
dart fix --apply --code=curly_braces_in_flow_control_structures lib/features/planner
flutter --no-version-check test --no-pub test/planner_widget_test.dart
dart format lib test
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub
flutter --no-version-check build apk --debug --no-pub
adb -s $device install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s $device shell am start -W -n com.example.life_os/.MainActivity
adb -s $device shell run-as com.example.life_os ls no_backup/life_os.sqlite
adb -s $device exec-out uiautomator dump /dev/tty
```

The focused database suite passed six tests and the Planner widget test passed. Corrected four braces lints and migration fixture cleanup after an overlapping instance warning and a Windows file lock in an intermediate test run. Final format checked 28 files unchanged. Analyzer clean. All 20 tests passed. Android debug APK built and installed in place on HONOR ALT-LX2. Cold launch returned OK. The database file and Home controls were visible. With LifeOS in focus, adb -s $device shell input tap $x $y exercised Planner, Next month, Previous month and Today using bounds from UI Automator. Agenda, Add task and Add event were visible after each tap. Month content changes were asserted in the widget tests. No fixture records were written to the phone.

Stopped at Phase 3 for review. Next manual check is a real Monday boundary with one opt-in repeat and one unfinished weekly task, plus day-of-event countdown expiry. Physical-device edits, TalkBack, time zone changes, process death and reboot remain untested in this phase.
### Phase 3 refinement · task controls on Home

- Moved lib/features/planner/weekly.dart to lib/features/home/weekly.dart and placed Weekly Objectives directly after the daily list in home.dart. The list starts expanded and can collapse. Independent progress, Add Weekly Objective and history remain visible. The same weekProvider, repository, schema v4, activity transactions, occurrences, Monday boundary, recurrence and recovery rules are retained. No data migration or task deletion.
- Updated lib/features/planner/{planner,editor,events,state,repository}.dart. Calendar indicators, date selection and long press now concern events only. All events uses scheduled date descending, then time and ID descending. Status labels use local calendar days with orange for today, green for upcoming dates and muted text for past dates. Upcoming pins stay nearest-first. Home retains the nearest pin.
- Updated the development package MASTER_SPEC, DECISIONS, ROADMAP, DESIGN_SYSTEM, ARCHITECTURE, ACCEPTANCE_TESTS and modules 01–03 to supersede task and reminder references on Planner.
- Updated test/{home_test,planner_test,planner_widget_test}.dart. The initial widget checks assumed the previous scroll position and a single event description. They now scroll to the visible controls and check the event in both agenda and list. Verified independent progress while collapsed, recurrence after Monday, history, calendar labels, event-only quick add, ordering and pin updates.

Final commands used the existing cached SDK setup. dart format lib test checked 28 files unchanged. flutter --no-version-check analyze --no-pub reported no issues. flutter --no-version-check test --no-pub passed all 20 tests. flutter --no-version-check build apk --debug --no-pub built the debug APK. Also ran flutter --no-version-check test --no-pub test/home_test.dart after updating the scrolling checks.

Android verification repeated adb -s $device install -r build/app/outputs/flutter-apk/app-debug.apk and adb -s $device shell am start -W -n com.example.life_os/.MainActivity. In-place upgrade succeeded on HONOR ALT-LX2, Android reported OK and the LifeOS process and database file were present. adb -s $device exec-out uiautomator dump /dev/tty did not expose LifeOS labels on this pass. No test records entered. Next manual check is scrolling to Weekly Objectives on the phone, collapsing it and reviewing the event-only Planner. Stop at the Phase 3 refinement.
## Phase 4 · Finance Tracker · 2026-12-21

### Scope and storage

- lib/core/db/{life_database,finance_schema}.dart and docs/development/schema/v5.sql add accounts, receivables, finance_operations and finance_entries to the existing SQLite database. Version 5 creates Online Bank, Bank and Cash exactly once with no balance entries. Retained existing tables, app ID, Android configuration and dependencies.
- lib/features/finance/{models,repository}.dart parse and store integer PHP centavos. Commas must be correctly grouped. Invalid precision, nonpositive posting amounts, invalid or archived accounts, self-transfer, insufficient balances, duplicate operations, stale receipt previews and overpayment are rejected. A zero target is allowed. Positive custom opening balances create a single credit. A safety limit of 9,000,000,000,000,000 centavos applies to amounts and combined balances to keep arithmetic within signed integer bounds.
- The ledger is the balance authority. Transfers are a single row with equal source debit and destination credit. Pending is expected minus valid linked receipts on noncancelled entries. Projected equals available plus pending. Cancellation affects only the remainder. A submit key is unique per sheet and checked in the same transaction as the posting. A second partial confirmation against a stale paid amount is rejected even with a different key. Validation replays effective postings before commit, including prior overdrafts. No ordinary finance operation writes a goal activity.
- lib/features/finance/{tracker,accounts,editor,shared,history,chart}.dart, lib/features/home/home.dart and lib/app/router.dart provide the Tracker root, shared Home totals and account counts, persistent hide/show setting, account creation and opening balance, rename/icons/order, zero-balance archive and restore, adjustments, entry forms, receipt preview, full/partial collection, cancellation and completed entry history. Reveal amounts before entering or correcting money. Masking applies to generated monetary values and charts. It does not redact arbitrary user-authored titles and notes or encrypt the database.
- Correct from transaction details. Originals are retained. Reversal and replacement are atomic and linked. The effective history excludes reversed originals and their offset rows and includes the replacement. History filters use the local effective date, type and account. Historical charts use effective daily closing balances with carry-forward between changes and no invented values before the first valid posting. The chart is included here at the user's explicit request. No Phase 5 allowance, reserves, savings or spending allocations, reminders, cloud or bank integration.
- The shared read model currently loads the local ledger and replays it in memory on writes and refreshes. This favors auditability over optimization. Profile large ledgers before adding incremental aggregates.

### Verification

Test files include test/{finance_test,finance_widget_test,accounts_widget_test}.dart plus v5 version expectations in test/{planner_test,storage_test}.dart and scrolling to the daily counter in test/home_test.dart. Test-only data stays in temporary or in-memory databases. Checks cover migration from a populated v4 database, file reopen, persistent privacy, centavos, account operations, duplicate and simultaneous receipts, partial and full collections, the package's projected-balance example, rollback on injected failure, correction and reversal, date filters, historical carry-forward, masking including semantics, Home updates and previous features.

Used the cached SDK and Android environment recorded under Phase 1. Commands included

```powershell
dart fix --apply --code=curly_braces_in_flow_control_structures lib/features/finance
dart format lib test
flutter --no-version-check test --no-pub test/finance_test.dart
flutter --no-version-check test --no-pub test/finance_widget_test.dart
flutter --no-version-check test --no-pub test/accounts_widget_test.dart
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub
flutter --no-version-check build apk --debug --no-pub
adb -s $device install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s $device shell am start -W -n com.example.life_os/.MainActivity
adb -s $device shell run-as com.example.life_os ls no_backup/life_os.sqlite
adb -s $device exec-out uiautomator dump /dev/tty
```

Initial tests exposed a circular Riverpod refresh after commit, stale schema expectations and an offscreen Home assertion. The repository now signals an independent revision provider on commit. Updated the tests and fixed analyzer findings. A Windows SQLite DLL lock during overlapping test runs cleared when rerun sequentially. Final format checked 40 files unchanged, analysis had no issues, all 32 tests passed, and the debug APK built successfully.

On the HONOR ALT-LX2, the in-place install succeeded. Android returned OK for a cold launch and the no-backup SQLite file was present. After confirming LifeOS had focus, adb -s $device shell input tap $x $y selected Tracker using UI Automator bounds. The live app exposed Finances, Available balance, Pending money, Projected balance, Balance history, Income, Expense, Transfer, My accounts and Add account. No financial test entries were created on the phone. On-device financial writes, crash/reboot recovery, large-ledger performance and release signing were not tested. Next device check is verifying a user-confirmed entry and balance masking across restart. Stopped at Phase 4 for review.
## Phase 5 — School allowance and savings goals (2026-12-21)

Complete for review. Tracker now opens Allowance and Savings. The additive v6 migration preserves the existing ledger. Default expectations are ₱300 on Mon/Tue/Wed/Fri. Schedule rules and dated exceptions never credit an account. Choose a whole savings percentage before confirming the first receipt. Each receipt retains its split, rounding savings to the nearest centavo and assigning the remainder to spending.

Only expenses explicitly linked to receipts count as allowance spending. Unallocated funds exclude linked spending and active receipt reserves. Contributions can also use existing account funds and stop at the goal target. Reserves reduce spendable funds without increasing owned balances. Estimates assume all future planned savings go to the displayed goal, looking ahead up to ten years.

Denver confirmed that dropping below target revokes achievement until funded again. A release preserves contribution history. Reaching target marks the contribution activity at confirmation time, with one active milestone per goal. No Vault UI work.

Files involved
- lib/core/db/{life_database,school_schema}.dart and docs/development/schema/v6.sql
- lib/features/finance/{models,repository,school,school_operations,tracker,accounts,editor,history,school_forms,allowance_page,savings_page}.dart
- test/{storage,planner,school,school_widget}_test.dart and this log

Verification
- dart format lib test — 48 files, one reformatted on final run.
- flutter --no-version-check analyze --no-pub — no issues.
- flutter --no-version-check test --no-pub — 39 passed, including v5 migration and reopen, duplicate prevention, correction, reserve protection, rollback, achievement revocation and re-funding, and Tracker flows.
- flutter --no-version-check build apk --debug --no-pub — built build/app/outputs/flutter-apk/app-debug.apk.

Next check is manual device upgrade and restart on the HONOR X7c. Verify old records, split, receipt, funding and release persist. Device installation and smoke testing were deferred.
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
User approved optional screenshot protection, off by default including upgrades. MainActivity.kt protects startup until life_database.dart reads the Drift preferences table. Settings/preferences.dart applies changes immediately and rolls back failed updates. No migration. test/screen_protection_test.dart covers initial value, restart, failure and disabling. dart format lib test completed, flutter --no-version-check analyze --no-pub clean, flutter --no-version-check test --no-pub 49 passed, flutter --no-version-check build apk --debug --no-pub succeeded. ADB install -r and launch succeeded on HONOR X7c. Next manually check screenshots with the toggle off and on. No redesign started.After launch the targeted dumpsys window check confirmed FLAG_SECURE was absent from the LifeOS window. No screenshot was taken.

## Phase 9 — Application-wide UI/UX redesign · 2026-12-21

Ready for visual review. The four supplied boards and written Phase 9 brief supersede earlier orange theme and annual heatmap guidance. The active tab follows the router. No production examples, app ID changes, dependency changes, finance calculation changes, device database operations or release packaging.

### Changes

- lib/app/theme.dart, components.dart, swipe.dart and router.dart plus lib/features/dashboard/presentation/dashboard.dart implement the palette, shared brand, rounded controls, semantic actions, reduced-motion handling and navigation indicator. Use the platform sans font to avoid new dependencies.
- lib/features/home/{home,progress,weekly,tasks,editor}.dart adds category selection, segmented progress, task cards and independent weekly controls. Swiping right requires release beyond threshold. A cancelled pointer cannot complete a task. Tapping opens the accessible action menu. Left swipe exposes edit and confirmed delete. Undo uses the expected post-completion revision and the existing transactional ledger revocation path.
- lib/features/planner/{planner,events,editor,repository}.dart applies event markers, selected-date agenda, icon-only creation, consistent event accents, date blocks, pins and edit/delete gestures. No event completion actions. Daily and weekly rows, all events and the Vault daily timeline use lazy builders. Existing transaction history remains lazy.
- lib/features/finance/{accounts,allowance_page,history,savings_page,shared,tracker}.dart updates financial cards, amount styles, action grid and account/goal presentation. Finance repositories and calculation models are unchanged.
- lib/features/vault/{archive,collections}.dart implements monthly heatmaps, activity summaries, original local times, compact collections and month rollover. Monthly archive lists earlier months with activity. Calendar navigation covers empty months. Existing annual statistics remain available. No protected storage claims.
- lib/features/settings/{preferences,backup}.dart applies shared controls and supports previous backup data. Settings, forms, editors, dialogs and secondary routes inherit the app-wide theme.
- lib/core/db/life_database.dart and docs/development/schema/v10.sql add nullable category columns on tasks, weekly_tasks and events and an optional accent index on events. Existing rows remain unset. Automatic event color uses the category, falling back to a stable ID-based accent. Recurrence and recovery carry category. Schema 9 backup rows gain null fields in memory before the existing staging and validation process. Historical timestamps are untouched.
- test/{archive_test,backup_test,home_test,planner_widget_test,redesign_test,widget_test}.dart and LifeOS_Development_Package/{DESIGN_SYSTEM,DECISIONS}.md updated.

### Verification

- dart format lib test — 59 files formatted or checked.
- flutter --no-version-check analyze --no-pub — no issues.
- flutter --no-version-check test --no-pub — all 55 passed. Includes invalid/cancelled drags, editing, deletion confirmation, undo, original release timestamps, category persistence and recovery, schema 9 migration and backup conversion, ledger history, leap days, four/six-week grids, local month rollover, 320dp and 2x text regression checks.
- flutter --no-version-check build apk --debug --no-pub — successful at build/app/outputs/flutter-apk/app-debug.apk.
- Inspected local 360x800 widget renders of all four primary tabs with isolated test data and a desktop test font. These are layout checks. Real device typography, gesture feel, TalkBack, haptics, keyboard and frame performance are pending.
- A cancellation test initially exposed drag-end handling on pointer cancellation. Fixed by requiring an explicit pointer-up. The Home regression test also needed to target the recovered copy instead of the historical row. Both passed on rerun.

Next review the debug APK on HONOR X7c before proceeding. No installation, Git publication, Phase 10, or release build performed. Existing Phase 8 limitations remain, including unavailable app lock and encrypted private collections.

## v1.1 post-installation refinements · December 21, 2026

Implemented the post-installation refinements and allowance clarification together. Ready for review. Existing app ID, four routes and personal storage were preserved. The v1.1 milestone uses a debug APK. No version-code change, uninstall, device installation, Git publication or Phase 10 packaging.

### Changes and decisions

- lib/app/swipe.dart and lib/features/home/{home,progress,state,tasks,weekly}.dart. Fixed checkmark space, subtle completion color, small floating Undo and centered weekly section. Task changes now use a dedicated revision signal in place of global clock invalidation. Home observes individual revisions and progress separately. The first geometry test reproduced a 16dp shift at 100% from percentage wrapping. The fixed-height week label passed the same test.
- lib/main.dart, lib/core/activity/ledger.dart, lib/features/planner/repository.dart and lib/features/vault/archive.dart. Provisional completion uses actual device time. Same-day revocation is atomic. Startup, resume and local date rollover finalize prior days without rewriting timestamps. Later changes do not invalidate finalized history. Confirmed individual removal hides the entry and its count without deleting the source. Previously deleted historical test entries require manual removal.
- lib/core/db/life_database.dart, docs/development/schema/v11.sql and lib/features/settings/{backup,preferences}.dart. Additive schema 11, earlier backup compatibility, validation and narrower reminder refreshes.
- lib/features/finance/{plans,plan_forms,planned_page,tracker,repository,school_operations,school_forms,savings_page,allowance_page}.dart. Stored forecast selection, payment history, actual-cost confirmation, reversal reconciliation, both savings sources, automatically derived expected entries, shared prompts, daily/weekly/monthly views, slider and combined receipt plus savings action. Hidden balances suppress confirmation cards. First use requires choosing the split. Use Allowance for school money, including missed dates. A direct allocation that exceeds the remaining target rolls back the receipt. Release linked savings before reversing the associated income.
- test/{tasks_test,planner_widget_test,redesign_test,refinements_test,refinements_widget_test}.dart. Updated the old cross-day undo expectation to exercise same-day undo separately from finalized history. Added migration, persistence, layout, integration and rollback tests. Updated MASTER_SPEC, ARCHITECTURE, DESIGN_SYSTEM, DECISIONS, ACCEPTANCE_TESTS and modules 01, 03, 04 and 06.

### Final verification

- dart format lib test — 64 files checked.
- flutter --no-version-check analyze --no-pub — no issues.
- flutter --no-version-check test --no-pub — 63 passed. Isolated backup staging emitted Drift's debug warning about multiple database instances. Restore testing used temporary databases only.
- flutter --no-version-check build apk --debug --no-pub — successful after regression tests. build/app/outputs/flutter-apk/app-debug.apk, 186663877 bytes.

Next check the in-place update on HONOR X7c, swipe feel with long lists, a background midnight rollover, and the allowance card with the user's schedule. Physical device frame timing and installation are unverified. Existing Phase 8 security and backup limitations remain.

## 2026-12-22 | Private Android release

### Scope and changes

- Kept the existing com.example.life_os ID, version 1.0.0+1, release signing configuration and schema 11. No database schema or migration changes. The installed version was debuggable. Retained the existing debug signing key for update compatibility. Store publication would require separate signing work.
- Updated lib/app/swipe.dart, lib/features/home/{home,weekly,state,tasks}.dart and lib/features/planner/{repository,planner,state,events}.dart. Removed the floating Undo action and its revision bypass. Normal right swipes and Mark incomplete still update the activity ledger. Kept error messages, confirmation dialogs and the separate savings correction workflow. Home requests current-week totals while history retains all dates. Planner indexes the event list by date and reuses it for the calendar and agenda.
- Updated lib/main.dart and lib/features/settings/preferences.dart. Background work no longer rebuilds the router. Reminder scheduling watches only enabled sources and refreshes on relevant changes, resume and calendar boundaries. Android advances upcoming alarms. Past task and event dates are excluded from reminder queries.
- Updated lib/features/vault/{archive,collections}.dart. Counts use grouped SQL, collection items load on demand and list rows build as they scroll. Avoided a full-text scan for empty searches and fixed empty filtered results. Updated lib/features/finance/{models,tracker,planned_page,savings_page}.dart to keep the last five postings in ID order before effective-date sorting, index payments for the planned list and bound the width of goal icons.
- Removed obsolete dashboard placeholders in lib/features/dashboard/presentation/dashboard.dart. The first release build identified a compiled reference to CupertinoIcons despite no direct uses in lib. Kept the existing font dependency and Flutter icon tree shaking. Updated LifeOS_Development_Package/{DESIGN_SYSTEM,ACCEPTANCE_TESTS,modules/01_HOME}.md for the current completion interaction.
- Updated test/{home,redesign,planner_widget,tasks,finance}_test.dart and added test/release_regression_test.dart. Covered reversals without a snackbar, weekly boundaries, recent corrections, reminder dependencies and Vault search, trash and restore.

### Validation

- `flutter pub get` succeeded. No dependency upgrades requested.
- `dart format lib test` checked 65 files. `flutter analyze` found no issues after correcting the new tests to use the installed Riverpod API. `git diff --check` passed.
- `flutter test --reporter expanded` passed all 66 tests, including migrations, backup restore, finance and ledger integrity, 320-wide layouts and 2x text. Isolated test databases still emit Drift's debug multiple-instance warning. No personal database was opened by the test suite.
- The first `flutter build apk --release` failed at R8 because Android's Java compiler skipped Portable.java under the Kotlin source directory. Moved it unchanged from android/app/src/main/kotlin/com/example/life_os/ to android/app/src/main/java/com/example/life_os/ and verified identical file hashes. The final `flutter build apk --release` succeeded with R8 and both icon fonts tree-shaken. The R8 mapping includes the helper. A generated test in the ignored build folder passed a backup round trip using `java --class-path build/app/intermediates/javac/release/compileReleaseJavaWithJavac/classes build/LifeOsReleaseCheck.java` on the host JVM.
- build/app/outputs/flutter-apk/app-release.apk is 61,573,495 bytes (58.7 MiB). Android SDK 36.0.0 `apksigner verify --verbose` verified the v2 signature. `aapt dump badging` confirmed the existing ID and version, no debuggable flag or INTERNET permission, and ARM64, ARMv7 and x86-64 support. The APK includes compiled libapp.so for all three ABIs.

### Device result

- Used `C:\Users\Personal\Downloads\AndroidSDK\platform-tools\adb.exe` with the requested wireless device. `adb -s 192.168.1.29:40265 get-state` returned device. Model ALT-LX2, arm64-v8a. `adb -s 192.168.1.29:40265 install -r build/app/outputs/flutter-apk/app-release.apk` returned Success. Package metadata retained the original first install time, updated the last update time, and removed DEBUGGABLE. No uninstall, data clearing, reset or signing conflict.
- `adb -s 192.168.1.29:40265 shell am start -W -n com.example.life_os/.MainActivity` returned ok with a 3,062 ms wait. The process stayed alive through the initial check. Android subsequently recorded a user-requested task removal. The reopened app was focused and running after 35 seconds. Filtered crash and startup checks found zero matching errors.
- Complete for private installation. Offline checks covered the release manifest and isolated local workflows. No network changes, personal record inspection, on-device backup restore or comparative frame profiling. Next manual checks are long-list scrolling and reminder delivery over a real midnight boundary.
