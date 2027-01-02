# How it's built

Resolve is two apps that follow the same rules: a web app in plain JavaScript and a native app in SwiftUI. They share a [backup format](BACKUP_FORMAT.md), and the tests open each one's files in the other.

| | Web | Native |
|---|---|---|
| Rules: dates, repeats, XP, ranks | `web/core.js` | `ResolveKit/Sources/ResolveDomain`, `ResolveData` |
| Storage | IndexedDB, one record per save | SwiftData |
| Screens | `web/app.js`, `web/style.css` | `App/` |
| Artwork and charts | `web/art.js`, `web/crest.js` | `App/Poster.swift`, `App/Emblem.swift` |

## Rules worth knowing

- **XP is a ledger, not a number.** Every award is one entry with a fixed key made from what earned it, so repeated taps, retries and combining devices can't award it twice. An undo adds a reversing entry. Rank is always worked out from the ledger.
- **The daily bonus** goes away if you undo one of that day's priorities. Planning another priority after earning it doesn't take it back.
- **Scheduled days carry the quest's creation time**, not the time they were generated, so opening one device later can't undo an edit made on the other.
- **Days are calendar dates with no time zone.** Only events have exact times. Daylight saving can't add or drop a day.
- **A change is saved whole or not at all.**
- **Goal history** keeps one value a day for each goal.
- **Charts never judge.** Goals show a steady pace and what would reach the target, not "behind" or "late".
- **Sample data is stored separately**, so it can't mix with real goals.

## Design

Each category color has its own drawn artwork. Everything is made from shapes in code, so there are no image files apart from the app icon. The crests are original: wings and points build up with each tier, and chevrons count the division. Both apps support light and dark mode, large text, reduced motion and screen readers.

XP amounts and tier thresholds are starting values. In a simulated year, light use reached Diamond I, balanced use Champion I, and heavy use Legend. Past XP keeps the amount it was awarded if the values change.

## Publishing the web app

Run `node web/stamp.mjs` after changing anything in `web/`, because devices only notice an update when that version changes. Pushing to `main` publishes it through GitHub Pages once its tests pass.
