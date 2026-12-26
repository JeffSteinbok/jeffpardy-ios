# Jeffpardy for iOS

An iOS companion for [Jeffpardy](https://github.com/JeffSteinbok/jeffpardy) with two focused experiences selected after launch:

- **Host Display** scans the private host QR code and renders rounds, clues, responses, and buzzer results natively from SignalR events.
- **Player** is a native SwiftUI player registration and buzzer connected directly to the Jeffpardy SignalR hub.
- **Nearby discovery** advertises the public game code with Multipeer Connectivity so players in the room can select it without typing.

## Requirements

- Xcode 27.2 (27B52) with the iOS 27.2 SDK to match CI
- XcodeGen
- iOS 17 or later

## Getting started

```bash
brew install xcodegen
xcodegen generate
open JeffpardyIOS.xcodeproj
```

Select a development team in the Jeffpardy target before running on a physical device.

## Server configuration

The default server is `https://jeffpardy.net`. Links on the retired `jeffpardy.azurewebsites.net` domain still open the app; that list lives in `JEFFPARDY_LEGACY_HOSTS`. To use a local or alternate server, change `JEFFPARDY_BASE_URL` in `project.yml`, then regenerate the Xcode project.

Local HTTP development also requires an App Transport Security exception. Prefer a trusted HTTPS development endpoint instead of adding a broad exception.

## Architecture

The launch flow asks whether to play or host. Host setup directs the user to the Jeffpardy website to create a game, then opens the private host-code scanner. Both the host display and latency-sensitive player buzzer are native SwiftUI experiences using the official `SignalRClient` Swift package.

Nearby discovery uses Multipeer Connectivity only to advertise the public game code and device name. It never shares the host code, and all gameplay continues through the existing SignalR server. Manual code entry remains available to players when local discovery is unavailable.

## TestFlight automation

`Publish TestFlight` can be started manually from the repository's **Actions** tab. `Ensure Fresh TestFlight Build` runs weekly and publishes through the same workflow when the newest App Store Connect build is at least 60 days old.

Configure these repository values under **Settings → Secrets and variables → Actions**:

| Type | Name | Value |
| --- | --- | --- |
| Variable | `APPSTORE_APP_ID` | Numeric App Store Connect app ID |
| Variable | `APPSTORE_ISSUER_ID` | App Store Connect API issuer ID |
| Variable | `APPSTORE_API_KEY_ID` | App Store Connect API key ID |
| Secret | `APPSTORE_API_PRIVATE_KEY` | Full contents of the `.p8` API private key |
| Secret | `APPSTORE_CERTIFICATES_FILE_BASE64` | Base64-encoded Apple Distribution `.p12` |
| Secret | `APPSTORE_CERTIFICATES_PASSWORD` | Password for the `.p12` |
| Variable | `APPSTORE_BETA_GROUPS` | Optional. Comma-separated external TestFlight group names |

### Beta App Review

`Publish TestFlight` uploads the build and stops there, which is all internal testers need. Tick **Also submit the build for TestFlight Beta App Review** when starting the run to additionally submit it — external testers need that approval, and only on the first build of a version. The step waits for the build to finish processing, fills in "What to Test" if the upload did not, submits it, and treats an already-submitted build as success. If `APPSTORE_BETA_GROUPS` names external groups, the build is handed to them as well, so approval releases it without another visit to App Store Connect.

Submission fails unless **Beta App Review Information** (contact details, and a demo account if the app needs a login) is filled in once under the app's TestFlight tab. App Store release remains a separate manual submission.

The API key requires App Manager access. The provisioning profile must be named `AppStore net.steinbok.Jeffpardy`. The workflows use a `testflight` environment, where optional deployment protection rules can be configured. Approval rules apply to both manual and 60-day freshness releases.

## TestFlight 1.1

Suggested What to Test

> Join a room with a saved player or enter a guest name. Try reconnecting before and after a vote. At the first intermission, compare two six-category Super boards, submit one vote and check the winning board. In a custom game try the individual category ballot. During Final, check that only the private host display shows the answer before reveal.

For the room path, use an authorized six-category game with a synthetic roster. Check that saved and guest identities stay separate on the same device. Try a long category title, VoiceOver, larger text, a tied vote and an expired vote. Verify that a disconnected player gets their receipt after reconnecting. Test without a roster as well.

## App Store preparation

See the [1.1 submission packet](AppStore/README.md) for metadata, a synthetic review game, screenshot generation and release holds.
