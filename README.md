# Contour

A private running log for iPhone. It reads your workouts straight from Apple Health every time you open it: route, elevation, pace, heart rate, power, steps, weight training, sleep and fitness. Everything stays on the phone.

**Putting it on TestFlight? Follow [docs/SETUP.md](docs/SETUP.md).**

| Folder | What it is |
|---|---|
| `Contour/` | The iPhone app in Swift. `HealthSync` reads Apple Health, `DocStore` saves to the phone, `WebHost` shows the screens |
| `web/` | The screens. `index.html` and `core.js` do the work, `native.js` connects them to the Swift side |
| `scripts/` | `build.sh` builds, signs and uploads. `asc.mjs` sets up App Store Connect. `simulator.sh` starts the app in a simulator |
| `test/` | `node test/native.js` checks the Apple Health connection with invented workouts |
| `art/` | The Blender files behind the icons, and the tool that made the map |

`project.yml` is the source of the Xcode project: run `xcodegen generate` to make `Contour.xcodeproj`.

Never put real workouts, keys or certificates in this repository.

The built-in street map covers Jerusalem. Runs elsewhere show their route on a plain grid.

Map data © OpenStreetMap contributors, Overture Maps. Heights: Mapzen, NASA SRTM.
