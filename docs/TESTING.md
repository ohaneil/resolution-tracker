# Testing and known limits

## Run the tests

From the project folder:

```sh
(cd ResolveKit && swift test)
web/test/run.sh
xcodebuild -project Resolve.xcodeproj -scheme Resolve -destination 'platform=iOS Simulator,name=iPhone 17e' test
```

The web tests need Node 22 or later. On a Mac with Xcode, `web/test/run.sh` also checks that each app opens the other's backups. `web/test/browser.js` runs through the web app's real screens; its first lines say how.

## Last results, January 1, 2027

| Check | Where | Result |
|---|---|---|
| Logic, storage and backup tests | Mac | Pass |
| Web logic tests, and each app opening the other's backups | Mac | Pass |
| Web app run-through, 27 checks | Chromium | Pass |
| Web app: install, open offline, update, back up, combine | Simulated iPhone 17, iOS 27.3 | Worked |
| Web app | A real iPhone | Worked |
| Native iPhone screen tests, 8 | Simulated iPhone 17e, iOS 27.3 | All 8 passed on the previous design. Rerun in progress on the current one |
| Main screens and exporting a backup | Mac app, by hand | Worked |

## Not tested yet

- The native app on a real iPhone
- Choosing a file in the Mac app's import window, and dragging quests between days
- A reminder arriving at its time
- VoiceOver by ear. Labels were checked with Xcode's accessibility audit

## Known limits

- Devices don't sync by themselves. Backups move data between them
- The web app can't send reminders
- The Mac app plans 60 reminders at a time, so open it every couple of weeks
- A stopped quest or archived category can't be brought back yet
