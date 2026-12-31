# Putting Contour on TestFlight

For the agent of the person who owns the Apple Developer account. The result: one tester installs Contour through TestFlight. It is an internal test, so there is no App Store release and no review to submit.

## Limits

- Work only on Contour. Don't change, remove or revoke any other app, certificate, profile, user or key.
- Don't buy anything, don't submit the app to the App Store, don't make an external group.
- The API key opens the whole developer account. Keep it out of chats, emails, logs, commits and pull requests. It belongs only in a file on the owner's machine and in the secrets of the owner's **own** copy of this repository.
- Read the code before you run it with that key: `scripts/build.sh`, `scripts/asc.mjs` and `.github/workflows/testflight.yml` are short.
- Ask the account owner before you make the Admin key and before you invite the tester. Leave sign-in codes, legal agreements and payments to them.

## What you need

1. A paid Apple Developer Program membership. The Team ID is on developer.apple.com under Membership.
2. The tester's Apple Account email, first name and last name.
3. A GitHub account, or a Mac with Xcode 26 or newer.

## 1. Copy the code

```
gh repo fork notdale613/contour-ios --clone && cd contour-ios
```

Open the Actions tab of the fork once and turn workflows on. GitHub keeps them off in a new fork. The **Check** workflow then builds the app and starts it in a simulator without any Apple account. Get that one green first.

## 2. Pick the App ID

Use one that belongs to the owner, such as `com.<owner>.contour`. It can't be changed later. `com.example.contour` is only a placeholder.

## 3. Make the API key

App Store Connect, **Users and Access**, **Integrations**, **App Store Connect API**, **Team Keys**, **+**.

- Name: `Contour`. Access: **Admin**. Apple's signing service refuses keys with a lower role.
- If the page asks to request access first, only the Account Holder can do that.
- Note the Key ID and the Issuer ID. The `.p8` file can be downloaded **once**.

```
export BUNDLE_ID=com.<owner>.contour ASC_KEY_ID=... ASC_ISSUER_ID=... ASC_KEY_FILE=/private/path/AuthKey_....p8
node scripts/asc.mjs check
node scripts/asc.mjs appid      # registers the App ID and turns on HealthKit
```

## 4. Make the app page

Apple does not allow this through its API. On appstoreconnect.apple.com: **Apps**, **+**, **New App**.

- Platform iOS. Language English. Bundle ID: the one from step 2. SKU: `contour`. Access: Full.
- The name has to be free in the whole App Store, so use something like `Contour Run Log`. The phone still shows "Contour".

Then `node scripts/asc.mjs check` should say that the app page is ready.

## 5. Invite the tester

```
node scripts/asc.mjs invite tester@example.com First Last
```

An internal tester has to be on the team. This gives the Marketing role, for Contour only. **They have to accept Apple's email themselves.** Carry on with step 6 meanwhile.

## 6. Build and upload

**On GitHub** (no Mac needed), in the fork:

```
R=<owner>/contour-ios
gh variable set BUNDLE_ID --repo $R --body "$BUNDLE_ID"
gh secret set APPLE_TEAM_ID --repo $R
gh secret set ASC_KEY_ID --repo $R --body "$ASC_KEY_ID"
gh secret set ASC_ISSUER_ID --repo $R --body "$ASC_ISSUER_ID"
gh secret set ASC_KEY_P8 --repo $R < "$ASC_KEY_FILE"
gh workflow run testflight.yml --repo $R
gh run watch --repo $R
```

**Or on a Mac**: `APPLE_TEAM_ID=... scripts/build.sh upload`

The script stops if the signed app has no Apple Health permission.

## 7. Give it to the tester

`node scripts/asc.mjs status` shows `VALID` when Apple has processed the build. After the tester has accepted the invitation:

```
node scripts/asc.mjs tester tester@example.com First Last
```

They get an email, install Apple's **TestFlight** app, install Contour, open it and allow what Apple Health asks for.

## 8. Afterwards

- **Every TestFlight build stops working after 90 days.** Set a reminder to pull the newest code and run the TestFlight workflow again about every 80 days. The tester taps Update. Their workouts stay on the phone.
- Keep the key for that, or revoke it and make a new one each time.

## Sending a new version

For when Contour is on TestFlight already. It is an update to the same app, with the same App ID, so nothing has to be set up again and the tester's workouts stay on the phone.

1. Get the newest code into the fork: `gh repo sync $R` (the default branch, `main`, is always the version to ship).
2. `gh workflow run testflight.yml --repo $R` and `gh run watch --repo $R`. On a Mac: `git pull`, then `APPLE_TEAM_ID=... scripts/build.sh upload`.
3. When Apple has processed it (usually a few minutes), testers in the internal group get it by themselves: TestFlight, Contour, Update.

The version number is `MARKETING_VERSION` in `project.yml`. The build number is made from the date and time, so it always goes up.

## If something goes wrong

| You see | Do this |
|---|---|
| A Swift compile error | Fix it in the fork and open a pull request. It compiled on December 31, 2026, so look first at what changed since |
| `Cloud signing permission error` | The key is not an Admin key. Make a new one |
| A message about an agreement | The Account Holder has to accept it on developer.apple.com or in App Store Connect, Business |
| `no Apple Health permission` | Run `node scripts/asc.mjs appid`, then build again |
| The profile does not include `healthkit.background-delivery` | On developer.apple.com, Identifiers, open the App ID, turn HealthKit off and on, save, then build again. If it still fails, remove that one line from `project.yml`: workouts then reach Claude when Contour is opened, not while it is closed |
| The name is taken | Pick another name for the app page. Nothing in the code changes |
| The build does not appear | Wait 15 minutes, then read the email Apple sends to the account owner |
| "The job was not acquired by Runner" | GitHub has no free Macs of that kind. Wait and start it again, or try the other kind with `-f mac=macos-26` |
| The upload asks for a newer SDK | The workflow picks the newest Xcode 26 on the Mac. Change that step, or the macOS image, to a newer one |
| The export fails for another reason | On a Mac signed in to the team: `xcodegen generate`, open the project, set the team and App ID, then Product, Archive, Distribute App, TestFlight Internal Only |

## Not yet proven

- `web/` and `web/native.js` are tested with invented workouts (`node test/native.js`).
- Version 2.0 compiles as a release build (**Check** workflow, December 31, 2026). An earlier build of it was tapped through in an iPhone simulator, where some of the automatic checks still failed. Nobody has used it on a real iPhone yet.
- `scripts/asc.mjs` and the upload have never run against a real Apple account.
- The live link (`server/`) is tested on a computer with a real MCP client. It has not run on Cloudflare or with a real iPhone.
- Background delivery from Apple Health has not been tried.
