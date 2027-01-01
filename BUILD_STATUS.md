# Build status

Updated January 1, 2027. Version 0.1.0.

## Works

- Onboarding, Today, Goals, milestones, quests with repeat rules, Calendar (Week and Day), Rank, Insights, Reflection, Settings
- XP ledger with undo, daily bonus, rank-up screen, rank history
- Reminders with quiet hours and rest days; permission is asked for only when one is turned on
- Backup export, and import by combining or replacing
- Separate sample data
- iPhone and Mac layouts, light and dark, large text

## Checks

| Check | Where | Result |
|---|---|---|
| Logic, storage and backup tests (57) | Mac | Pass |
| Web logic tests (13), and each app opening the other's backup | Mac | Pass |
| Screen tests (8) | Simulated iPhone 17e, iOS 27.3 | Pass. The reminder test failed once in the full run because iOS remembered an earlier refusal; it was corrected and passed on its own rerun |
| Main screens, adding a quest, exporting a backup | Mac app, by hand with sample data | Worked |

Run them from this folder:

    (cd ResolveKit && swift test)
    xcodebuild -project Resolve.xcodeproj -scheme Resolve -destination 'platform=iOS Simulator,name=iPhone 17e' test

The reminder test only sees the permission question on a simulator that has not refused it before.

## Not tested

- A real iPhone: installing, renewing after 7 days, and whether data survives a reinstall
- Choosing a file in the import window. The import itself is covered by tests
- A reminder actually arriving at its time
- VoiceOver by ear. Labels were checked by Xcode's accessibility audit
- Dragging quests between days

## Known limits

- iPhone and Mac do not sync by themselves
- A free Apple Account means the iPhone app must be reinstalled every 7 days
- Reminders are scheduled up to 60 at a time, so open the app every couple of weeks
- XP amounts and tier thresholds are starting values waiting for your approval

## Waiting on you

- Nothing for the web app yet: its logic is done and its screens are being built
- Your iPhone model and iOS version
- XP amounts and tier thresholds
