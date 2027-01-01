# Resolve

Open the iPhone web app: https://ohaneil.github.io/resolution-tracker/

A private goal and accountability app for one person. Plan quests, finish them, earn XP, and move up the ranks. Days off never cost anything.

- `App/`: iPhone and Mac app in SwiftUI
- `ResolveKit/`: dates, repeats, XP, ranks, storage and backups, with tests
- `UITests/`: iPhone screen tests
- `web/`: the iPhone version that opens from the Home Screen, works offline and has no 7-day limit. Plain HTML, CSS and JavaScript with nothing to install
- `docs/`: [setup](docs/SETUP.md), [backup format](docs/BACKUP_FORMAT.md), [decisions](docs/DECISIONS.md)

See [BUILD_STATUS.md](BUILD_STATUS.md) for what works and what hasn't been tested.

There is no account, tracking or server. Goals stay on the device, and backup files are kept out of this repository.
