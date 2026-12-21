# Design system
## Tokens
| Token | Hex |
|---|---|
| Background | #151310 |
| Surface | #231E19 |
| Elevated / bottom sheet | #30261E |
| Border | #49392C |
| Orange primary | #F58B43 |
| Primary text | #F9F3EB |
| Secondary text | #B2A396 |
| Muted icon | #8C8074 |
| Completed task surface | #302116 |
| Success / confirmed savings | #A9CBA3 |
| Heatmap 0/1/2/3/4 | #2D2721 / #593A23 / #92502B / #C66A32 / #F58B43 |

Inter typography (bundle licensed font locally if feasible; otherwise use Android/system sans). 16dp page inset, 12dp card spacing, primary cards radius 20dp, smaller cards 14dp; 44–48dp minimum touch targets. Large balance and percentage numerals, aligned decimal values, concise readable typography. No decorative filler slogans. Use theme tokens; verify contrast and text scaling (no rigid tiny text). Dynamic edge-to-edge safe areas and system navigation. Respect reduced motion; 200–300ms normal transitions; light haptics on completion.
## Screen hierarchy
- Home: local date/greeting/settings → progress card (completed/total, ring) → Mon–Sun completion strip → collapsible recovery card (when needed) → today task rows and add → collapsible Weekly Objectives with separate progress, add and history → nearest upcoming pin → future finance summary.
- Planner: monthly calendar with Today, previous/next and swipe → selected date’s event agenda and Add event → upcoming pins → all events by descending scheduled date. Default date-status colors are primary orange for today, success green for upcoming days and secondary text for past days. Pair each color with a readable label.
- Finance: title → available balance/distribution → pending/projected → four quick actions → accounts → receivables → recent activity. Secondary routes for allowance, allocations, savings, transaction history and charts; expose visible access from finance screen. Don't crowd Home.
- Vault: search → activity summary & heatmap → timeline/milestones/review → collections grid and pinned items, optional private access.
## Components
Task row with title, priority as needed and accessible state; completed rows muted/struck, reversible. Calendar distinguish selected/today and event indicators beyond color alone. Finance cards account icon, name, formatted amount and details. Pending card shows description, outstanding balance, status, Receive. Bottom sheets for add/edit/confirm; keyboard insets, validation, cancellation and error feedback; no fake buttons.
Activity annual heatmap horizontal scroll, month labels, weekday rows, accessible day tap targets or a larger month grid alternative; selected day details, no future contributions, separate no data from zero. Do not render as static image. All values in previous demos are examples only.
## Device
Portrait Android 14 / HONOR X7c; use logical dp and responsive layout instead of assuming physical pixel size. Test narrow screens, large text, keyboard, bottom navigation, dark surfaces, back navigation and process death. Light theme is optional later, warm dark primary.