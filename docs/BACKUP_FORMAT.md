# Backup format

A backup is one JSON file. `format` is `resolve-backup` and `version` is `2`. The fields are defined in `ResolveKit/Sources/ResolveData/Backup.swift`.

- Moments are seconds since 1970. Calendar days are separate values with no time zone.
- `ledger` holds every XP award and every undo. Rank is worked out from it and is never read as a number from the file.
- `metricPoints` is the history of each goal's number, one value a day. It was added in version 2. Version 1 files still open.
- `tombstones` lists deleted items so combining can't bring them back.

**Import** reads and checks the whole file before changing anything. A damaged file, a file from a newer version, or any other kind of file is refused. The app saves a copy of your current data in `Application Support/Resolve/Backups` first.

- **Combine**: XP entries are joined by their fixed keys, so the same quest finished on two devices counts once. For everything else the newest edit wins.
- **Replace**: current data is removed and the file takes its place.

Backups are not encrypted. They contain your goals and reflections, so keep them somewhere private and out of source control.
