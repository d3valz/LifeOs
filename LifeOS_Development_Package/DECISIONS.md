# Decision register
Status: confirmed unless explicitly marked proposed. User preferences override proposed defaults.

## Confirmed
- Warm dark orange reference direction; four primary tabs; personal Android app for HONOR X7c, offline first.
- Daily progress based on completed / assigned tasks, variable number, daily reset and selective carryover with manual recovery.
- Planner calendar days clickable with agenda; weekly tasks reset; upcoming events can be pinned.
- Finance manual adjustments AND transaction logging, simple balances and transactions (no general budgets), partial/full pending receipts with descriptions, available/pending summaries on Home.
- Later extension: ₱300 expected on Monday, Tuesday, Wednesday, Friday, varies based on holidays, suspension, events; savings goals and spending/saving percentage. Supersedes earlier exclusion of savings goals, not exclusion of full monthly budgeting.
- Vault connected to all dashboards with GitHub-inspired heatmap for completed goals; timestamp is actual completion click. Recheck/undo must not inflate counts.

## Proposed / not explicitly confirmed
| Decision | Suggested default | Handling |
|---|---|---|
| Weekly boundary | Monday 00:00 local | Implement as documented provisional setting |
| Weekly recovery | Selective manual carryover like Home | Confirm before enabling final behavior |
| Recurring weekly objectives | Optional templates | Defer until confirmed or user requests |
| Home pinned events | Nearest one, below main tasks | Opt-in; Planner-only by default pending confirmation |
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
