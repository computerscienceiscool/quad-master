# Quad Master - Issue Tracker

## Bugs

### High Priority
049 ALL: Completed tasks only reset at cold start; an app left open or resumed past midnight keeps yesterday's completions (app_state.dart:52)
050 ALL: No platform runner projects exist, so the app cannot be built or run on any device (see 050-platform-runners-and-identity.md)
051 ALL: Setup screen does not scroll; Next and Create Board are unreachable with the keyboard open or on small phones (setup_screen.dart:58)
052 ANDROID: Finishing today's daily tasks cancels every future reminder, and weekly-only boards never get one (notification_service.dart:79)
053 ANDROID: Notification permission is never requested on Android 13+, so every notification is silently dropped (notification_service.dart:49) [unverified]
054 ANDROID: Exact-alarm scheduling throws on Android 12+ without the permission, so no reminder is scheduled (notification_service.dart:269) [unverified]
020 ALL: Reminder switches and times are never saved or passed to the scheduler: _saveNotificationSettings() is an empty stub (settings_screen.dart:320)
021 ALL: Settings screen always shows hardcoded reminder defaults instead of the stored settings (settings_screen.dart:26)

### Medium Priority
004 ALL: No error handling for Hive storage operations; a failed save leaves memory and disk out of step (storage_service.dart, app_state.dart)
027 ALL: One undecodable stored record makes startup throw, leaving the app on the loading spinner forever (storage_service.dart:121)
055 WINDOWS: Hive boxes are written loose into the user's Documents folder under generic file names (main.dart:33)
056 WINDOWS: A failure before runApp leaves a blank window, and a second instance always fails on the Hive lock (main.dart:37)
057 ALL: Undo rebuilds the streak from 90-day-trimmed history, cutting long streaks to about 89 days or 12 weeks (app_state.dart:257)
058 ALL: Broken streaks are never zeroed, so summary, badges and share text keep showing dead streaks (app_state.dart:62)
059 ALL: Weekly Summary counts today's completion flags instead of this week's history, so it reads 0 after every reset (app_state.dart:412)
060 ALL: App shortcuts are ignored while the app is running, and 'Weekly Summary' opens Settings (main.dart:70, home_screen.dart:32)
061 KINDLE: Quick Add dialog overflows when the keyboard opens; quadrant and frequency pickers become unreachable (home_screen.dart:87)
062 ALL: Two of the four quadrant task-count badges are always hidden under the menu button and the centre circle (quadrant_tile.dart:40)
063 WINDOWS: Task edit, delete and template actions need press-and-hold or drag, and nothing is keyboard reachable (task_item.dart:67)
064 ALL: Privacy policy and user guide make untrue claims: encrypted storage, a delete-all-data flow, quadrant deletion (privacy_policy_screen.dart:136)
065 ALL: Contact addresses, website and app group id were invented; replace with the GameShoutOut identity (see 050-platform-runners-and-identity.md)
066 IOS: Share board and share list fail on iPad because no sharePositionOrigin is passed (settings_screen.dart:153)
067 ANDROID: Streak milestone notification is dismissed immediately by the reminder reschedule's cancelAll() (notification_service.dart:77) [unverified]
068 ALL: Adding or deleting tasks never reschedules reminders, so new users get none until they complete a task (app_state.dart:174) [unverified]
069 ANDROID: Repeating reminders freeze the text from scheduling time, such as 'Only 1 tasks left' (notification_service.dart:272) [unverified]
070 ALL: Reminders are anchored to UTC and the next day is found by adding 24 hours, so they shift after DST or travel (notification_service.dart:240)

### Low Priority
025 ALL: Overlapping reminder reschedules can leave stale reminders armed after every task is done (app_state.dart:390)
031 ALL: Day and week arithmetic uses 24-hour Durations, breaking streaks, resets and the summary week start across DST changes (task.dart:48, summary_screen.dart:247)
071 ALL: The undo window is wiped by any dialog, bottom sheet or popup menu, not only by changing screens (main.dart:19)
072 ALL: UndoClearingObserver notifies during the first build, raising a framework error on every debug launch (main.dart:20)
073 ALL: Summary averages day streaks with week streaks, streak labels are wrong for weekly tasks and for 1, and weekly milestones say 'Day Streak' (app_state.dart:416, summary_screen.dart:120)
074 ALL: Double-tapping a checkbox completes the next task too, because completeTask is not idempotent (app_state.dart:209)
075 ALL: Overlapping completions leave an orphaned undo timer that clears another task's undo early (app_state.dart:236)
076 ALL: Share text shows completed tasks unchecked, shares empty lists, and uses em dashes (app_state.dart:446)
077 ALL: Daily and Weekly screens congratulate users who have no tasks, with no way to add one (daily_screen.dart:59)
078 ALL: Long quadrant names overflow the Quick Add dropdown and the Pillar footer (home_screen.dart:111, see also 039)
079 ALL: Undo toast covers the add-task bar and the last rows of the Daily and Weekly lists (pillar_screen.dart:217)
080 ANDROID: Pillar screen overflows in phone landscape with the keyboard open; the task list shrinks to zero height (pillar_screen.dart:42)
081 ALL: Add from Template sheet and Create Template dialog do not scroll, so long lists and the keyboard hide content (pillar_screen.dart:244, templates_screen.dart:214)
082 WINDOWS: Enter does nothing in the setup wizard and name dialogs, and Escape does not cancel the add bar (setup_screen.dart:124)
083 ALL: White text on green, orange and cyan quadrants and the amber 'Weekly' label fall below 3:1 contrast (color_utils.dart:24, center_circle.dart:96)
084 ALL: Centre circle is sized from window width only: labels overflow at large text sizes and it turns elliptical in short windows (center_circle.dart:17)
085 ALL: 'Total completions' shows the 90-day-trimmed history length, contradicting the streak beside it (task_item.dart:228)
086 IOS: First launch renders nothing until the notification permission prompt is answered (main.dart:40) [unverified]
087 WINDOWS: Unguarded plugin calls throw unhandled exceptions on Windows and web: quick actions, notifications, home widget (main.dart:70) [unverified]

## Features

### High Priority

### Medium Priority
033 ALL: Implement home widget click handler (home_widget_service.dart:65-68)
088 ALL: Show completed tasks in a collapsed section with a way to reopen them once the undo window has passed
090 ALL: Add a 'Delete all data' action in Settings, which the privacy policy promises

### Low Priority
035 ALL: Add silent failure logging for home widget updates (home_widget_service.dart:44-45)
089 ALL: Allow changing quadrant colours after setup; the state layer already supports it

## Improvements

### High Priority
007 ALL: Add widget tests for core UI components

### Medium Priority
036 ALL: Standardize error handling patterns across services
091 ALL: No test covers StorageService, and the task tests assert same-day double counting and use the real clock

### Low Priority
037 ALL: Extract magic numbers to constants (streak milestones, cleanup days, widget limits)
038 ALL: Add structured logging throughout app for debugging
039 ALL: Improve task name validation (length limits, whitespace-only, special chars)
040 ALL: Prevent duplicate quadrant colors in setup screen
092 ALL: analysis_options.yaml is missing, so flutter_lints never runs
093 ALL: USER_GUIDE.md and FEATURES.md describe controls that do not exist
094 ALL: Load the 10-year timezone database, and skip timezone setup where notifications are unsupported

## Platform-Specific

### Windows
041 WINDOWS: Notifications not supported; needs flutter_local_notifications 19.5 plus Windows identity values from JJ (see 050-platform-runners-and-identity.md)

### Android
042 ANDROID: Native WidgetProvider not implemented for home widgets
095 ANDROID: When android/ is created it needs AGP 8.6+, core library desugaring, NDK 27 and the notification receivers in the manifest (see 050-platform-runners-and-identity.md)

### iOS
044 IOS: Native Widget extension not implemented (requires Swift)

### Web
046 WEB: HomeWidget package not supported - needs conditional disable/fallback

### Kindle Fire

### Linux
047 LINUX: App never starts on Linux or macOS: notification init throws before runApp (notification_service.dart:40)

---

## DONE

✓ 048 ALL: App did not compile on Flutter 3.27: Color.toARGB32, DropdownButtonFormField.initialValue and home_widget 0.4.1 (2026-12-11)
✓ 096 ALL: .gitignore lacked generated-file entries; .dart_tool, build, plugin files and local settings were tracked (2026-12-11)
✓ 017 ALL: Array index access without bounds check in home_screen.dart (2026-12-11) - closed, not reachable: every board has exactly 4 quadrants
✓ 018 ALL: board.quadrants.first accessed without empty check (2026-12-11) - closed, not reachable: every board has exactly 4 quadrants
✓ 019 ALL: Array index access without validation in templates_screen.dart (2026-12-11) - closed, not reachable: every board has exactly 4 quadrants
✓ 022 ALL: Stream subscription memory leak in home_widget_service.dart (2026-12-11) - closed, not a leak: HomeScreen state lives for the whole process
✓ 023 ALL: No validation that board has exactly 4 quadrants in createBoard() (2026-12-11) - closed, its only caller always passes 4
✓ 024 ALL: Blank catch block silently swallows migration errors (2026-12-11) - closed, no v1 data has ever existed
✓ 026 ALL: TextEditingController not disposed in dialog builders (2026-12-11) - closed, no user-visible effect
✓ 028 ALL: Force unwrap of lastCompletedTask (2026-12-11) - closed, the null check runs in the same synchronous build
✓ 029 ALL: Color.lerp null return force unwrapped (2026-12-11) - closed, both arguments are always non-null
✓ 030 ALL: Potential division by zero in average streak calculation (2026-12-11) - closed, already guarded by isEmpty
✓ 032 ALL: Implement notification settings persistence and loading (2026-12-11) - closed, duplicate of 020 and 021
✓ 009 ALL: Optimize summary stats calculation with memoization (2026-12-11) - closed, no measurable benefit
✓ 034 ALL: Implement quick actions native code for iOS/Android (2026-12-11) - closed, the plugin registers shortcuts at runtime
✓ 043 ANDROID: Native shortcuts.xml not implemented for quick actions (2026-12-11) - closed, only needed for static shortcuts
✓ 045 IOS: Native Info.plist shortcuts config not implemented (2026-12-11) - closed, only needed for static shortcuts
✓ 006 ALL: Add unit tests for Task model and AppState (2026-01-11)
✓ 010 ALL: Add navigation observer for automatic undo state clearing (2026-01-11)
✓ 002 ALL: Undo timer uses Future.delayed instead of cancellable Timer (2026-01-11)
✓ 003 ALL: No validation of quadrantId before adding task (2026-01-11)
✓ 001 ALL: Unsafe firstWhere() calls crash app if ID not found (2026-01-11)
✓ 005 ALL: Debug print() statements in production code (2026-01-11)
✓ 013 ALL: Fix deprecated Color.withOpacity - use withValues() (2026-01-11)
✓ 014 ALL: Fix deprecated TextFormField value - use initialValue (2026-01-11)
✓ 015 ALL: Fix deprecated Color.value - use toARGB32 (2026-01-11)
✓ 016 ALL: Fix deprecated color accessors red/green/blue (2026-01-11)
✓ 012 ALL: Fix CLAUDE.md file naming docs (2026-01-10)
✓ 008 ALL: Clarify emoji policy - allowed for streak badges, notifications, share text (2026-01-10)
✓ 011 ALL: Improve week calculation clarity in Task model (2026-01-10)
