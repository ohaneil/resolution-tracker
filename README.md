<p align="center"><img src="App/Assets.xcassets/AppIcon.appiconset/mac-256.png" width="112" alt="Resolve icon: a gold crest"></p>
<h1 align="center">Resolve</h1>
<p align="center">A private goal tracker for iPhone and Mac. Plan small quests, finish them, and climb from Bronze to Legend.<br>No account, no ads, no tracking. Days off never cost you anything.</p>
<p align="center"><a href="https://ohaneil.github.io/resolution-tracker/"><strong>Try it in your browser</strong></a> &nbsp;·&nbsp; <a href="https://github.com/ohaneil/resolution-tracker/releases/latest"><strong>Download for Mac</strong></a></p>

![Today, Goals, a goal with its chart, and Rank on iPhone](docs/images/iphone-light.png)

## Try it

To look around first, choose **Look around with sample data** on the opening screen.

| On | Do this |
|---|---|
| **iPhone** | Open [the web app](https://ohaneil.github.io/resolution-tracker/) in Safari. Open the page menu beside the address, then **Share > View More > Add to Home Screen**. Open Resolve from its new icon and set it up there. |
| **Any other device** | Open [the web app](https://ohaneil.github.io/resolution-tracker/) in a current browser. |
| **Mac** (macOS 26 or later) | Download the zip from [the latest release](https://github.com/ohaneil/resolution-tracker/releases/latest), unzip it, and drag Resolve into Applications. macOS will block it the first time, because the app isn't registered with Apple. [How to open it](docs/INSTALL.md#mac). |

The web app works offline after the first visit.

## What it does

- **Today** stacks your priorities as posters, with the next one in front. Finish them all for a bonus.
- **Goals** break into milestones and quests. Each goal gets a chart that suits it: a line for a number like GPA, dots for things you count, a path for milestones.
- **Calendar** shows the week, or one day hour by hour.
- **Rank** shows your crest, all 22 steps, where your XP came from, and roughly when you'll reach the next tier.
- **Insights and Reflection** look back at your weeks, without scolding.
- **Backups** are plain files. Two devices can be combined without counting anything twice.

![Calendar week, Calendar day, a goal's milestones, and Insights in dark mode](docs/images/iphone-dark.png)
![Goals on the Mac](docs/images/mac-goals.png)

Screenshots show made-up sample data.

## How XP works

| Finish | XP |
|---|---:|
| A routine | 20 |
| A standard quest | 30 |
| A major quest | 50 |
| Every priority you planned for the day | 50 bonus |
| A weekly reflection | 50 |
| Your weekly target | 150 |
| A big milestone | 500 |
| A major yearly goal | 2,000 |

Ranks run from Bronze to Legend at 60,000 XP. Nothing random, no leaderboards, and missing a day never takes XP away. Undoing something takes back only what it earned.

## Your data

Everything stays on your device. Nothing is sent anywhere, and there's no server to send it to. That also means **you are responsible for backups**: clearing your browser's data or deleting the web app erases your goals. Devices don't sync by themselves.

## Build it yourself

The web app is plain HTML, CSS and JavaScript with nothing to install:

```sh
git clone https://github.com/ohaneil/resolution-tracker.git
cd resolution-tracker
python3 -m http.server 4173 --bind 127.0.0.1 --directory web
```

Then open http://localhost:4173. For the Mac and native iPhone apps, open `Resolve.xcodeproj` in Xcode and press Run. See [Install](docs/INSTALL.md) for signing.

| Folder | What's inside |
|---|---|
| `web/` | The web app and its tests |
| `App/` | The Mac and iPhone app, in SwiftUI |
| `ResolveKit/` | Dates, repeats, XP, ranks, storage and backups, with tests |
| `UITests/` | Screen tests for the native iPhone app |
| `docs/` | [Install](docs/INSTALL.md), [how it's built](docs/ARCHITECTURE.md), [testing and known limits](docs/TESTING.md), [backup format](docs/BACKUP_FORMAT.md) |

Found a problem? [Open an issue](https://github.com/ohaneil/resolution-tracker/issues). Please don't attach a backup file, because it contains your goals.

## License

[MIT](LICENSE). You can use, change and share it, as long as you keep the copyright notice.
