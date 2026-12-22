# Acceptance tests
Run unit tests for domain, database integration in temporary DB, widget tests for interactions, and real Android smoke tests where available. Use injected clock and fictional fixture records only in tests. Record pass/fail/not run.
## Foundation
- Launch offline on HONOR X7c; all four tabs work, back navigation, safe areas, large text, keyboard, no overflow; no fake balances/tasks/history; default accounts zero. Preserve state after app restart and device restart. Upgrade migration keeps records.
## Home / time
- Given 4 pending tasks, check one → 25%, all → 100%; add one → 80%; undo, delete/reschedule immediately recomputes; zero → 0%. Equal weight regardless of priority.
- Midnight rollover while active and after being closed: previous stats intact, new date shows only assigned tasks; no autocarry. Skip multiple days; no duplicate snapshots. Manual recover unfinished once; original unchanged; new pending included in today's total. Older history recoverable.
- Weekly strip distinguish zero assigned, 0% assigned, future and historical values. Scheduled date vs completion local date distinct.
- Weekly Objectives follows Today’s Main Tasks. Collapse and expand without changing data. Add, complete, undo and recheck independently of daily counts. Verify actual tap time, Monday rollover, history, optional repeats and selective recovery without duplicates.
## Planner
- Navigate months, leap February, year boundaries and Today. Past/future selection shows events only. Long press opens Add event. No daily or weekly task labels, markers, editors or controls, even for dates with stored tasks.
- Check All events across months in descending scheduled order with date-status text and color. Edit dates and verify reordering. Pin nearest first, show only the nearest on Home, preserve unpinned and elapsed events. Events never affect task percentages.
## Finance
- All balances initially zero; custom accounts rename and reorder. Opening balance once. Income 1000, expense 150, transfer 500: source/destination correctly adjusted, combined transfer unaffected; reject insufficient funds/self-transfer/archiving nonzero.
- Manual balance change produces adjustment; reverse/correct with audit. Pending 3500 + 850, available 18000 → projected 22350. Receive 1000 → available 19000, pending 3350, projected unchanged; outstanding 2500. Receive remainder → status received, hidden from active list, history retained. Reject overpay/zero/negative/multiple taps/invalid account. Cancel remainder only, received money retained. Transaction failing midway leaves no partial writes. Centavo precision incl 0.01.
- Home values reactively update; mask persists after restart. Transfer not income/expense; ordinary expense not contribution; no daily/weekly reset. History filters accurate; historical chart no invented data.
## Allowance & savings
- Monday/Tue/Wed/Fri expected 300 each; not credited until confirm; suspend Tue → expected full week 900 (assuming other paid days); configurable event/holiday and receipt variance. Confirm twice → one income. Partial school week/no receipt → no actual allocation.
- 50% test receipt 300 → planned save 150/spend 150; 3 receipts → 450 each; rate 40% → new receipt planned 120/180; historical values unchanged. 1 cent split rounding sums exactly; no division zero.
- Allocate 500 existing cash to goal → owned total unchanged, spendable reduced 500, goal +500; prevent same funds reserved twice/exceeding account, release/transfer/reversal preserve invariant. No leftover called saved until confirmed. Goal target completion correct, forecast explicitly conditional.
## Activity & Vault
- Schedule Monday, click complete Tuesday 16:15 → Tuesday heatmap cell, exact time; midnight boundary and timezone change preserve local date captured. Uncheck/recheck changes active timestamp and count only once; title edits don't alter timestamp. Resets preserve ledger. Linked daily and weekly distinct completion vs duplicate action handled explicitly. Finance savings confirmation creates event; same receipt reaching target no redundant count. Revoking contribution updates view and related milestone.
- Year/month calendars alignment, leap year, future cells, filters, tap daily timeline sorted by timestamp; all summaries match database. Private info not leaked.
## Privacy & backup (when implemented)
- Notification denial doesn't block app; cancel/reschedule correct. App locks on background/timeout, protected item/search/attachment unavailable when locked, no plaintext cache/log/backup. Wrong passphrase or corrupted backup rejected with original data untouched; round-trip includes attachments, finance/receivables and activity timestamps; schema upgrade preserves.
## Device / release
- Airplane mode all core flows, process killed mid-write, reopen after date rollover, Wi-Fi reconnect, storage limits, accessibility and 48dp controls. Confirm flutter analyze/test/build results, install APK on actual HONOR X7c, test upgrade without data loss. Document anything not run.

## v1.1 post-installation refinements · December 21, 2026

Verify stable card geometry at 100%, cancellation, completion without a snackbar, reversal by menu or right swipe, deletion and rollover on daily and weekly records. Check original timestamps and individual Vault removal. Verify schema 10 upgrade and reopening, forecast selection, insufficient unreserved balance, one payment per plan, correction and reversal. Test both savings funding modes, delayed school receipts, duplicate rejection, skip, split changes and atomic receipt with optional goal funding. Ensure no projection creates income or a purchase achievement.