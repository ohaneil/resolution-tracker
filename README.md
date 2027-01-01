# Resolve

A private goal and accountability app for one person. Plan quests, finish them, earn XP, and move up the ranks. Days off never cost anything.

- `App/`: iPhone and Mac app in SwiftUI
- `ResolveKit/`: dates, repeats, XP, ranks, storage and backups, with tests
- `UITests/`: iPhone screen tests
- `web/`: a version for iPhone that runs from the Home Screen with no 7-day limit. In progress: the logic is done, the screens are not
- `docs/`: [setup](docs/SETUP.md), [backup format](docs/BACKUP_FORMAT.md), [decisions](docs/DECISIONS.md)

See [BUILD_STATUS.md](BUILD_STATUS.md) for what works and what hasn't been tested.

There is no account, tracking or server. Goals stay on the device, and backup files are kept out of this repository.
