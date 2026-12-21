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