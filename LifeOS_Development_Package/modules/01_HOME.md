# 01 — Daily Dashboard (confirmed)
## UI
Greeting based on local time and current date, settings, large ring and completed/total, Monday–Sunday daily completion strip, collapsible previous-day unfinished recovery (only when applicable), Today's Main Tasks with plus, Weekly Objectives, nearest upcoming pinned event and future finance card. Scroll vertically, four tabs fixed. Completion animates with subtle haptic and accessible feedback.
## Tasks
Title required, optional description, priority low/normal/high, scheduled local date (defaults today), optional time/reminder. Add/edit/delete/reschedule/complete/uncomplete; confirmation or undo for destructive operations. No fixed count. All equal weight. Completed/assigned ×100 rounded nearest integer; 0 for no tasks. Add/remove/reschedule/recheck updates immediately. Distinguish no-tasks day, 0% with tasks, future dates (dash).
## Reset
At local midnight or next startup/resume, archive historical snapshot and list; show only current date's scheduled tasks. New day may already have planned tasks. No autocarry. Detect changes while active and after downtime. History remains accessible.
Recover individual unfinished tasks from yesterday or older history. New pending task for today with source reference and no completion timestamp; retain previous record/statistics; prevent duplicate source recovery same target date, mark recovered in recovery view. Do not silently move original. Completing recovered task writes one actual-time activity. Keep historical daily statistics frozen when tasks change. Events, savings and reminders excluded from progress.

## Weekly Objectives
Place directly below Today’s Main Tasks, before the nearest event. Show the Monday–Sunday dates, independent completed/total and percentage, a separate Add Weekly Objective action, and weekly history. Collapsing the list keeps progress and these controls visible. Objectives can be edited, deleted, checked or unchecked. They never change the daily ring or day strip.

Start a new week at local Monday midnight. Finalize past counts and retain original rows, including after downtime. Carry over only selected unfinished objectives. Optional repeats produce one pending occurrence per week. Prevent duplicate recovery and recurrence. Completion and undo update the shared ledger atomically at the actual tap time. See module 06.

## v1.1 post-installation refinements · December 21, 2026

Completion preserves ordering, title width and checkmark space. Keep the category strip and subtle success tint. Omit the completion snackbar. Swipe again or use Mark incomplete to reverse a completion. Home observes row revisions separately from progress. Weekly objectives use one rounded group with a centered date range, independent periwinkle progress ring and counter. Preserve recovery, recurrence and collapse. Show today's unconfirmed allowance on eligible dates when amounts are visible.