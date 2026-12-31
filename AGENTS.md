Putting Contour on TestFlight: follow docs/SETUP.md, including its limits. Never commit keys, certificates or real workouts.
This repository is the source of truth for Contour. `web/` is shared by the iPhone app and the web version: put iPhone-only text in `class="inapp"` and web-only text in `class="inweb"`. Run `node test/native.js` before you push.
