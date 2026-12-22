# LifeOS design system · Phase 9

The approved Phase 9 brief replaces the previous warm-dark visual direction. The Home, Planner, Tracker and Vault boards illustrate hierarchy and interaction. Screens use native Flutter widgets and actual records. The current route always determines the selected tab.

## Palette

| Role | Hex | Application |
|---|---|---|
| Background | #11151B | Scaffold and app bar |
| Card | #202630 | Panels and neutral rows |
| Elevated | #29313C | Inputs and elevated content |
| Border | #323B47 | Separators and outlines |
| Primary text | #F2F4F5 | Headings, titles and amounts |
| Secondary text | #A7B0BC | Supporting details |
| Teal | #8CCDC0 | Navigation, selected date, notes, available balance |
| Apricot | #F1AE88 | Personal, daily ring, allowance and bookmarks |
| Periwinkle | #A8B5EF | Academic, Edit, transfer and documents |
| Sage | #A8D6B2 | House-work, completed tasks, income and savings |
| Gold | #E9C784 | Pending money and ideas |
| Coral | #E79494 | Destructive actions and expenses |
| Lavender | #C5B8EE | Journal |

Use InkTone and the shared ThemeData in lib/app/theme.dart. Shared widgets live in lib/app/components.dart and lib/app/swipe.dart. Use Android system sans with 28dp page headings, 21dp sections, 16dp titles and 13–14dp supporting text. Use 16dp page insets, 8–12dp related gaps, 14–20dp rounded cards and subtle borders. Honor safe areas, keyboard insets and platform text scaling. Pair color cues with labels or symbols.

## Interaction

- Home shows the local greeting, independent daily and weekly progress, tappable week strip, history, recovery, daily tasks, collapsible weekly objectives, nearest pinned event and masked or visible finance summary.
- Task cards use an optional narrow category marker. Unset categories are neutral. Swipe right and release at 38% of row width, bounded to 88–168dp, to toggle completion. Cancellation resets the row. Use the tap menu or another right swipe to mark incomplete. Do not show a completion snackbar. Left swipe exposes Edit and Delete. Confirm before deletion. Long press opens the editor.
- Planner is event-only. Show the selected and current day distinctly. Explicit event colors take precedence over category and automatic colors. Use the same color on the month grid, agenda, pins and latest-first list. Event gestures never record completion.
- Tracker retains explicit Income, Expense, Transfer and Pending actions. Pair financial summaries when space allows. Wrap or stack on narrow screens. Honor masking and keep amounts tied to the shared ledger.
- Vault uses Monday–Sunday rows and four to six week columns for one civil month. The intensity scale is #29313C, #365B57, #518B7D, #70B4A4 and #A8E3CF for 0, 1–2, 3–4, 5–6 and 7+ active ledger records. Outside dates are blank. Future dates are muted and unavailable. Use the date picker as an alternative to compact cells. Group the timeline under one date and show original local confirmation times. Monthly archives and year statistics are derived from the same ledger.
- Collections and Settings use the same controls, form fields and dialogs. Private remains unavailable until independently verified. Keep screen protection opt-in.
- Maintain four persistent branches, a rounded teal selection, short settling transitions and a 300ms progress animation. Respect reduced motion. Avoid continuous decorative animations and network-loaded assets.

## Device checks

Review portrait layouts on HONOR X7c / Android 14, including long names, large text, keyboard, back navigation, reduced motion, TalkBack actions, vertical scrolling during gestures, and restoration after process termination.


## v1.1 post-installation refinements · December 21, 2026

Use a fixed-width completion indicator and one-line progress figures. Center the weekly ring and counter, keeping objectives left aligned. Show allowance allocations with apricot spending and sage saving. Use gold for selected planned costs, coral for insufficient funds, and retain masking. Show a concise preview before payment or combined receipt confirmation.