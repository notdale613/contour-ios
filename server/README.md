# Contour live link

A private mailbox between the Contour iPhone app and Claude. The app sends every change here, and Claude reads it as an MCP connector. It runs in the owner's own free Cloudflare account.

[![Deploy to Cloudflare](https://deploy.workers.cloudflare.com/button)](https://deploy.workers.cloudflare.com/?url=https://github.com/notdale613/contour-ios/tree/main/server)

1. Tap the button, sign in, tap Deploy, and copy the address that ends in `workers.dev`.
2. In Contour: You, Settings, Claude live link. Paste the address and tap Connect.
3. Tap Copy my Claude link. In Claude, add a custom connector, paste it, and choose no sign-in.

## How it is protected

- The first phone that connects owns the mailbox. Both keys are random, made on the phone, and kept in its Keychain. The server stores only their hashes.
- Claude's link holds the reading key. It can read everything here and change nothing. **Anyone who has the link can read the log**, so it can be replaced in the app at any time.
- Turning the link off erases everything stored here.
- Photos are never sent.

## How fresh it is

While Contour is open, a change arrives about a second later. While it is closed, Apple Health wakes it when a finished workout reaches the iPhone. iOS decides the exact moment, and keeps Apple Health locked while the phone is locked. A workout that is still going on is not in Apple Health yet.

`npm i && npm i --no-save @modelcontextprotocol/sdk && node test.mjs` checks all of it on a computer.
