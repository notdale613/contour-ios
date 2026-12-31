# Carrying on with Contour

For whoever builds Contour further. Read `AGENTS.md` first, then this. To put a version on TestFlight, see "Sending a new version" in [SETUP.md](SETUP.md).

## Where the code is

- `main`: version 2.0. It compiles as a release build.
- `look-next`: newer. It holds fixes for 13 bugs a reviewer found, and is being built and tested. It goes into `main` once it compiles. Start from it if it is ahead of `main`: `git log --oneline origin/main..origin/look-next`.

Another agent is still working on `look-next`. Work on a branch of your own (or in your fork), and fetch before you start and before you push. Never force-push `main` or `look-next`.

## What the owner wants

- The screens look exactly like the owner's mockup, a screen recording that is not in this repository. The measured sizes and colours are in `Contour/Look.swift` and in the screens. Sizes are for a 375 point wide iPhone and grow with `U`.
- Apple's own components, with Liquid Glass on iOS 26. Dark, orange, miles.
- Maps and Record stay as they are.
- No paywall and nothing for sale. No other company's name or logo. No invented friends, likes or numbers: everything comes from the owner's own activities.
- The gallery holds only photos the owner added.
- Only the iPhone app. `web/` is its engine and stays.
- The activity page scrolls smoothly and stays where it is while workouts come in. Its map can be pulled open, pulled open further, moved and zoomed.
- The muscles on the body in a weight workout can be tapped and saved.
- Claude reads the log through the owner's own mailbox (`server/`), without uploads by hand.
- Separate, fresh reviewers each rate looks, functions and bugs, until all three are at least 9 out of 10.

## Where it stands (December 31, 2026)

- Bugs: 6 out of 10 in the first round. The fixes are on `look-next` and not rated again. Looks and functions are not rated yet.
- The first simulator run compiled, but some of its tests failed. The causes seen in the pictures are fixed; a complete run that passes has not been seen yet.
- Never tried on a real iPhone: version 2.0, background delivery from Apple Health, and the mailbox on Cloudflare.

## Checking a change

1. `node test/native.js`, and `node test.mjs` in `server/` after a change there.
2. Push. The **Check** workflow builds the app and taps through it on GitHub's Macs, which takes a while. `[skip ci]` in the commit message leaves it out. A new push to the same branch stops the run before it.
3. Its `screenshots-…` artifacts hold a picture of every screen. `python3 scripts/preview.py <folder with the pictures> <new folder>` makes a page of them that can be tapped through (needs `pillow` and `numpy`).
4. On a Mac: `scripts/simulator.sh`, or start the app with `-demo` for an invented log.

GitHub often has no free `macos-26` machines, so the workflows use `macos-15-intel`. Xcode gives up on long expressions: keep them short, and don't mix `Double` and `CGFloat`.
