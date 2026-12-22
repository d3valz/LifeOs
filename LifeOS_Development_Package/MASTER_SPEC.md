# LifeOS master specification
## Product
A private personal Android operating system for Denver, designed for everyday school, project and financial organization on HONOR X7c. No registration, ads, subscriptions or backend. Light footprint, local-first, fast one-handed portrait use. Four tabs, consistent warm-dark design.
## Navigation
- Home: personalized daily dashboard, daily tasks, independent collapsible Weekly Objectives, selective recovery, nearest upcoming pin and future finance summary.
- Planner: interactive event calendar, selected-day event agenda, upcoming pins and color-coded event list ordered by descending scheduled date.
- Tracker: Finance is the initial functional module; accounts, receivables, activity, allowance, allocation and savings. Optional future tracker modules are not MVP commitments.
- Vault: Life Archive heatmap and dated timeline, milestones and private personal collections.
- Settings: name, accessibility, privacy, reminders, backup/restore. No fifth primary tab.
## Cross-module behavior
All modules share SQLite repositories and reactive state. Home manages all daily and weekly tasks. Planner is reserved for events. Weekly objectives are independent; creating a linked daily action is not equivalent to finishing the objective. Events and finance reminders never contribute to task percentages. Finance card reflects ledger totals. Planner remains event-only. Vault records meaningful confirmed completion events at actual click time, categorized and filterable, not scheduled time. Historical snapshots and ledger survive resets. Notes/ideas may explicitly create linked tasks; receipt attachments link to transactions if implemented. See module docs for specifics.
## Scope
Core confirmed: daily dashboard with manual carryover, weekly objectives on Home, clickable event Planner with pinned events, multiple finance accounts/receivables/transactions/partial payment/Home summaries, allowance schedule with exceptions and spending/saving percentage, savings goals, connected Vault heatmap for completed goals with precise timestamps. Vault collections and additional analytics are design proposals; see DECISIONS.md. No automatic bank integration or broad monthly category budgeting. Savings and allowance were added after initial finance scope and are now included.
## Quality
Persistent offline operation; no fabricated sample records in real app; correct date handling, transaction integrity, accessible UX, migration-safe storage and user-controlled backup. Prefer small vertical slices over a big-bang implementation.
## References
See module docs, architecture, acceptance tests, and original conversation images included under ui_references. Mockups do not override requirements; sample values are illustrative.

## v1.1 post-installation refinements · December 21, 2026

Home, Vault, Planned Spending, Savings and Allowance follow the v1.1 additions to modules 01, 03, 04 and 06. Retain the four existing destinations. No release packaging or new accounts. The allowance clarification is part of this update.