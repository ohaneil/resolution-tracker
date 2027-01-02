# Build status

Updated January 1, 2027. Version 0.1.0.

## Works

- Onboarding, Today, Goals, milestones, quests with repeat rules, Calendar (Week and Day), Rank, Insights, Reflection, Settings
- Poster design with artwork for each category, a history of each goal's number, and charts inside goals and on Rank
- XP ledger with undo, daily bonus, rank-up screen, rank history
- Reminders with quiet hours and rest days; permission is asked for only when one is turned on
- Backup export, and import by combining or replacing
- Separate sample data
- iPhone and Mac layouts, light and dark, large text
- Web app for iPhone: everything above except reminders. It opens offline and can undo the last import or erase
- The Mac app is installed in Applications
- The web app is live at https://ohaneil.github.io/resolution-tracker/ and has been opened with the network blocked

## Checks

| Check | Where | Result |
|---|---|---|
| Logic, storage and backup tests (60) | Mac | Pass |
| Web logic tests (15), and each app opening the other's backup | Mac | Pass |
| Web app flows (27 checks, `web/test/browser.js`) | Desktop browser | Pass |
| Web app by hand: Add to Home Screen, opening with the server off, updating, backing up to Files, opening and combining a backup | Simulated iPhone 17, iOS 27.3 | Worked |
| Native iPhone screen tests (8) | Simulated iPhone 17e, iOS 27.3 | Passed on the earlier design. Not finished on the poster design |
| Web app on a real iPhone | The owner's phone | Works, as the owner reported |
| Main screens, adding a quest, exporting a backup | Mac app, by hand with sample data | Worked |

Run them from this folder:

    (cd ResolveKit && swift test)
    web/test/run.sh
    xcodebuild -project Resolve.xcodeproj -scheme Resolve -destination 'platform=iOS Simulator,name=iPhone 17e' test

The reminder test only sees the permission question on a simulator that has not refused it before.
## Not tested

- The native iPhone app on a real iPhone: installing, renewing after 7 days, and whether data survives a reinstall
- Choosing a file in the Mac's import window. The same step works in the web app, and the import itself is covered by tests
- A reminder actually arriving at its time
- VoiceOver by ear. Labels were checked by Xcode's accessibility audit
- Dragging quests between days

## Known limits

- iPhone and Mac do not sync by themselves
- A free Apple Account means the iPhone app must be reinstalled every 7 days
- Reminders are scheduled up to 60 at a time, so open the app every couple of weeks
- XP amounts and tier thresholds are starting values waiting for your approval

## Waiting on you

- XP amounts and tier thresholds
