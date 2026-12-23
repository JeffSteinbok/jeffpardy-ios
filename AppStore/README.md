# Jeffpardy 1.1 · US English

**Unlisted submission draft only.** Keep this separate from TestFlight. Restore the in-app privacy link after the approved site is live and before App Review. No App Store Connect state was inspected or changed. Recheck against the selected binary.

## Product page

| Field | Proposed value |
| --- | --- |
| Name | Jeffpardy |
| Subtitle | Live trivia buzzer & display |
| Primary category | Games / Trivia |
| Keywords | quiz,buzz,teams,scoreboard,party,game night,host,clues,rounds,group |
| Privacy policy URL | https://jeffpardy.net/privacy |
| Support URL | https://jeffpardy.net/support |

**Promotional text**

Turn your phone into a buzzer or keep the next clue and answer close at hand on a private host display.

**Description**

Joining a Jeffpardy game? Open the link from your host, scan the player QR code or type the six-character game code. Choose your name and team, then watch for BUZZ. Tap to ring in and follow the scores as your team plays. In the final round, enter your point wager and response.

Hosting instead? Set up your game at jeffpardy.net on a separate computer or tablet. Scan the private host QR code with the app to see categories, clues, answers and buzzer results. Keep that screen facing the host. Nearby players can discover the public game code when the host display is connected and discovery is available.

You need an internet connection and a live web-hosted game. The host display requires a camera with supported QR scanning. Players can always enter a code manually.

**What's New** (only for an update, verify against the last public build)

Compare both six-category boards during a room vote and see which board won. Choose a saved player when your host has a room roster, or join with a name as before.

## Review Notes

Copy the following after merge and a clean walkthrough. Confirm the sample link works without authentication. Provide a monitored review contact privately in App Store Connect. No sign-in is needed for the custom game path.

> We intend to distribute Jeffpardy as an unlisted app. This is a live multiplayer companion. One reviewer can operate both sides with a desktop browser and an iPhone or iPad. Please stay online and leave the desktop game open.
>
> 1. Open https://jeffpardy.net/host in a fresh private desktop window. Leave Access Code blank. Choose Edit Game Data JSON. Replace all editor text with the contents of https://raw.githubusercontent.com/JeffSteinbok/jeffpardy-ios/main/AppStore/review-game.json and click OK. This original arithmetic game uses the custom game option. No archive credentials are needed.
> 2. For player review, click Enter Game Lobby. On iOS choose Play a Game, enter the six-character lobby code, tap Continue, enter team Orbit and player Comet, then Join Game. The lobby should list the player. Alternatively scan the player QR beside the game link. Nearby access is optional.
> 3. Click Start Game in the browser. After the intro and category reveal, select a regular clue on the board. Click Activate (a) in the Buzzer controls. Tap BUZZ on iOS, then mark Right (z) in the browser and check the score. Choose End Round. At intermission, if voting is available, select Set up category vote and Open vote with the two default candidates. On iOS choose one and tap Submit Vote. After voting closes confirm winners and start the next round. End that round to try final point wagers and responses.
> 4. For host display review, start a fresh custom game as in step 1. Before entering the lobby, choose Host a Game > Scan Host Code in the app on a supported physical device, allow camera access and scan the private secondary window QR on the web setup page. Keep it private. Enter the lobby and join using the lobby player link in another browser tab or a second device. Start Game and select a clue. The app shows the host's clue and answer. Activate the buzzer and buzz from the web player to see the result. With local discovery enabled, a second nearby iOS player can also find the game.
> 5. Close the tabs when done. If the session expires, repeat step 1 to generate fresh codes.

**Preflight** — [review-game.json](review-game.json) has two six-category rounds with five clues each and one final clue. The live host bundle exposes the import and lobby controls. The web source skips room registration without stored access. Still test the complete flow on production with synthetic aliases, including camera permission denial, manual join, nearby discovery, reconnection and a second device. **The custom path covers category votes only.** For the full-board ballot the owner must provide renewable, dedicated access to an authorized room privately, including any necessary sample QR or video. Add those instructions to Review Notes and verify saved-player access with a synthetic roster. Start a six-category game in that room, end round one and select Start vote. Choose one board on iOS, submit, resolve any tie in the browser, then Confirm board and Start round. Verify the winning board on both screens. Keep services available throughout review. Never use a personal session or publish host credentials.

## Unlisted request draft

> Jeffpardy is for hosts and participants in scheduled group trivia games. The organizer distributes joining instructions directly to the group. The app requires a live web session and either the group's player code or the host's private QR. Someone finding it through search cannot play a standalone game. A direct App Store link would let organizers include installation alongside game instructions for people using their own devices, without requiring one organization's device management. The link could be forwarded. Sessions still require the appropriate game code.

Confirm actual groups, organizer relationship, invitation channel, expected device/user counts, regions, managed-device mix and why public discovery and organization distribution are unsuitable. Anyone can start a custom web game. If the intended audience is the general public, revisit eligibility. Do not claim organizational restrictions, guaranteed acceptance or confidential distribution.

## Release gates

1. Resolve [privacy, support and rights](readiness.md). Verify the correct app record and bundle, agreements, pricing, territories, EU trader status where applicable, copyright holder/year, updated age-rating questionnaire and any applicable regional game licenses. Confirm actual content, user input, web access and simulated wagering when answering. Do not guess the rating or claim tested accessibility features without evidence.
2. Check [Apple's current upload requirements](https://developer.apple.com/news/upcoming-requirements/). The published floor is Xcode 26 with iOS/iPadOS 26 SDK or later. CI targets Xcode 27.2 and SDK 27.2. Keep iOS 17 minimum and both device families. Verify the selected release build reports 1.1 and a unique build number. The existing workflow sets the build from UTC automatically. TestFlight approval is separate.
3. Inspect the generated screenshots in `AppStore/screenshots/` against the actual build and [Apple specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/). Provide 1–10 in-use images per required size. Check iPhone Dynamic Island medium (1206 × 2622), large (1320 × 2868) and iPad 13-inch (2064 × 2752). Check iPhone Duo requirements again for April 2027 onward with SDK 27.1+. Run `bash AppStore/capture.sh` from the repo root on a matching Xcode Mac to regenerate. It builds an unsigned temporary simulator copy with synthetic data and no live join. Check orientation, clipping, alerts, status bar and absence of personal data before use.
4. Only after owner approval, use [Public distribution](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/set-distribution-methods/) for the new request. Stop if already privately distributed and check Apple's new-record requirement. Select [Manually release this version](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option/) and verify it persisted. Disable any scheduled or automated release. Check whether an earlier public version is already live.
5. For a new app, submit a final build for App Review with the unlisted note **before** filing the [unlisted request](https://developer.apple.com/support/unlisted-app-distribution/). An already listed app can also request conversion. Hold at Pending Developer Release until both approvals, confirmed Unlisted App status in Pricing and Availability, verified direct link and separate explicit owner release authorization. On denial or delay keep holding. Never fall back to public release automatically.
