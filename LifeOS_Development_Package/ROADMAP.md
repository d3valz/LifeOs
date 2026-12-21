# Implementation roadmap
Every phase: inspect existing code and decisions, plan, implement narrow vertical slice, format/analyze/test, Android smoke if connected, record manual steps and evidence in docs/development/PROGRESS.md. Commit/checkpoint only with user approval; never modify existing user work blindly.
1. Foundation: baseline inventory, preserve existing app ID, theme and reusable components, responsive 4-tab shell plus settings route, Riverpod, GoRouter, Drift database/migrations and injected clock; empty states, smoke tests. No mock user data. Verify build on HONOR X7c. Do not proceed automatically.
2. Shared activity/time domain and Home: task repository, real CRUD, completion and ledger transaction, daily reset/recovery/history and calendar-date rules; Home progress ring, week strip, test date rollover. No fake stats.
3. Planner: real monthly agenda, shared scheduled tasks, weekly objectives/progress/reset, pinned events; resolve weekly recovery/recurrence/Home pins with user first. Notifications later if needed.
4. Finance core: ledger/account mutations, receivables/partial receipt, transfer, reversals, activity/history, Home card, privacy toggle. Verify centavo arithmetic and atomicity before adding extras.
5. Allowance & savings: ask default split/virtual reserve workflow; schedules/exceptions/confirm, goals, reserve integrity, allocations, actual vs planned; optional finance chart and reminders.
6. Vault activity: annual/monthly interactive heatmaps, filters, daily chronological timeline, linked milestones, accurate history after reset, accessibility; test all source modules.
7. Approved Vault collections: notes, journal, ideas, bookmarks, file imports progressively; only build additional features user approves. Connect explicit linked tasks/receipts.
8. Settings, notifications, encryption, backup/restore. Do not expose security claims before testing. Review data handling.
9. Optional modules (after approval): habits, focus, wellness, long-term goals, projects, global quick add/search, widgets/share integration. Keep four-tab shell.
10. Hardening: Android 14 device test, startup/performance, airplane mode, process death, date shift, text size, backup migration; release APK signing with user's own secure key, document install/upgrade. No claim of tested release without actual results.
