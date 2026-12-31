# Where Contour stands

The code is finished by the owner's agent, here. The owner's friend only compiles it and puts it on TestFlight, the same way as the first version: same App ID, same Apple account, so it arrives as an update and the workouts stay on the phone.

## Which version to compile

`main`, once the owner says it is ready. It is always the version to ship. `look-next` is the next one, still being built and tested; it goes into `main` when it is good.

If something does not compile, tell the owner the error instead of changing the code, so that both sides keep the same app.

## What the owner wants

- The screens look exactly like the owner's mockup, a screen recording that is not in this repository. The measured sizes and colours are in `Contour/Look.swift` and in the screens. Sizes are for a 375 point wide iPhone and grow with `U`.
- Apple's own components, with Liquid Glass on iOS 26. Dark, orange, miles.
- Maps and Record stay as they are.
- No paywall and nothing for sale. No other company's name or logo. No invented friends, likes or numbers: everything comes from the owner's own activities.
- The gallery holds only photos the owner added to an activity, so not those of a post. "Appearance: Dark" is a line of the mockup; there is only the dark look.
- Only the iPhone app. `web/` is its engine and stays.
- The activity page scrolls smoothly and stays where it is while workouts come in. Its map can be pulled open, pulled open further, moved and zoomed.
- The muscles on the body in a weight workout can be tapped and saved.
- Claude reads the log through the owner's own mailbox (`server/`), without uploads by hand.
- Separate, fresh reviewers each rate looks, functions and bugs, until all three are at least 9 out of 10.

## Where it stands (December 31, 2026)

- Bugs: 6, then 7 out of 10. Functions: 7 out of 10. What both found is fixed on `look-next` and not rated again. Looks is not rated yet.
- The first simulator run compiled, but some of its tests failed. The causes seen in the pictures are fixed; a complete run that passes has not been seen yet.
- Never tried on a real iPhone: version 2.0, background delivery from Apple Health, and the mailbox on Cloudflare.

## Checking a change

1. `node test/native.js`, and `node test.mjs` in `server/` after a change there.
2. Push. The **Check** workflow builds the app and taps through it on GitHub's Macs, which takes a while. `[skip ci]` in the commit message leaves it out. A new push to the same branch stops the run before it.
3. Its `screenshots-…` artifacts hold a picture of every screen. `python3 scripts/preview.py <folder with the pictures> <new folder>` makes a page of them that can be tapped through (needs `pillow` and `numpy`).
4. On a Mac: `scripts/simulator.sh`, or start the app with `-demo` for an invented log.

GitHub often has no free `macos-26` machines, so the workflows use `macos-15-intel`. Xcode gives up on long expressions: keep them short, and don't mix `Double` and `CGFloat`.
