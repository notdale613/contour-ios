# Contour

A private running log: a native iPhone app in Swift, installed through TestFlight. There is no web version. It reads your workouts straight from Apple Health every time you open it: route, elevation, pace, heart rate, power, steps, weight training, sleep and fitness. It stays on the phone, unless the owner connects a private live link so Claude can read it.

**Putting it on TestFlight for the first time? Follow [docs/SETUP.md](docs/SETUP.md). It is there already? Go straight to [Sending a new version](docs/SETUP.md#sending-a-new-version).**

| Folder | What it is |
|---|---|
| `Contour/` | The iPhone app in Swift. `HealthSync` reads Apple Health, `DocStore` saves to the phone, `Screens/` are the screens, `Sums` works out challenges, trophies and predictions, `Live/` sends changes to the owner's mailbox, `WebHost` runs the engine in `web/` |
| `server/` | The owner's private mailbox on Cloudflare, which Claude reads through MCP. See [server/README.md](server/README.md) |
| `web/` | Part of the app, not a website: the engine that turns Apple Health workouts into activities, plus the Record screen, route list, plan editor and trimming. `img/` holds all icons |
| `scripts/` | `build.sh` builds, signs and uploads. `asc.mjs` sets up App Store Connect. `simulator.sh` taps through the app in a simulator and takes a picture of every screen |
| `Tests/` | The taps: `ScreensTests.swift`, with the invented log in `Contour/Demo.swift` |
| `test/` | `node test/native.js` checks the Apple Health connection with invented workouts |
| `art/` | The Blender files behind the icons, and the tool that made the map |

`project.yml` is the source of the Xcode project: run `xcodegen generate` to make `Contour.xcodeproj`.

Never put real workouts, keys or certificates in this repository.

The built-in street map covers Jerusalem. Runs elsewhere show their route on a plain grid.

Map data © OpenStreetMap contributors, Overture Maps. Heights: Mapzen, NASA SRTM.
