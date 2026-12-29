# Jeffpardy 1.1 · US English

**Public App Store submission draft.** Keep this separate from TestFlight. Hold merge and distribution until the approved privacy and support pages are live and the home screen Privacy Policy link works. No App Store Connect state was inspected or changed. Recheck against the selected binary.

## Confirmed submission scope

Plan a **public, searchable App Store listing** for **Jeffpardy** in the **United States and Canada only**. The intended audience spans all ages. Once the listing is live, add a direct link from jeffpardy.net. Downloading the app does not join a game. Players still need a live session and hosts must keep the private host QR secure.

This is US English copy. Confirm Canadian localization and support coverage separately. The intended audience does not establish an App Store age rating or a Kids category selection. Name availability and rights remain open.

## Product page

| Field | Proposed value |
| --- | --- |
| Name | Jeffpardy |
| Subtitle | Live trivia buzzer & display |
| Primary category | Games / Trivia |
| Keywords | quiz,buzz,teams,scoreboard,party,game night,host,clues,rounds,group |
| Privacy policy URL | https://jeffpardy.net/ios/privacy |
| Support URL | https://jeffpardy.net/ios/support |

**Promotional text**

Turn your phone into a buzzer or keep the next clue and answer close at hand on a private host display.

**Description**

Jeffpardy turns your iPhone or iPad into a buzzer or a private host display for a live trivia game at jeffpardy.net.

Joining a game? Open the link from your host, scan the player QR code or type the six-character game code. Enter a team or pick one from the lobby. Play as a guest with a name of your choice, or select your saved player if your host has a roster.

Watch for BUZZ. Tap to ring in and follow the team scores. If your host opens a vote, choose a category or compare two boards and vote for the one you want to play. In Final Jeffpardy, lock in a point wager, watch the shared screen for the clue and send your response before time runs out.

Hosting instead? Set up your game at jeffpardy.net on a separate computer or tablet. Scan the private host QR code inside Jeffpardy to pair directly, or scan with Camera and choose Open in app. See categories, clues, answers and buzzer results. In Final, read the clue and correct response together on your private screen. Keep that screen facing the host. Nearby players can discover the public game code when the host display is connected and discovery is available.

You need an internet connection and a live web-hosted game. Scanning a QR code requires a supported camera. Players can always enter a code manually.

**What's New** (only for an update, verify against the last public build)

Choose Guest or Saved player when joining. Compare two six-category boards, submit your vote and see the winning board. Open the private host display from Camera or scan directly in the app. The host can read longer answers and see the Final clue and response together. If the host removes you, the app returns you to game entry.

## Review Notes

Copy the following after merge and a clean walkthrough. The raw link matched the repository fixture without authentication on 2026-12-29. Recheck before review. Keep the final notes including room instructions within [Apple’s 4,000-byte limit](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/). The Privacy Policy link is on the initial role chooser. Provide a monitored review contact privately in App Store Connect. No sign-in is needed for the custom game path.

> Jeffpardy is a live trivia companion for public distribution in the US and Canada. One reviewer can run the live game with an iPhone or iPad and a desktop browser. Stay online and keep the host tab open.
>
> 1. Open https://jeffpardy.net/host in a fresh private desktop window. Leave Access Code blank. Choose Edit Game Data JSON. Replace all editor text with the contents of https://raw.githubusercontent.com/JeffSteinbok/jeffpardy-ios/main/AppStore/review-game.json and click OK. This custom game needs no sign-in.
> 2. For player review, click Enter Game Lobby. On iOS choose Play a Game, enter the six-character lobby code, tap Continue, type Orbit under Team, select Guest, enter Comet under Guest name and tap Join Game. If the roster is unavailable, stay on Guest. The lobby should list the player. Alternatively scan the player QR beside the game link. Nearby access is optional.
> 3. Click Start Game in the browser. After the intro, use Next or Space to advance the category reveal. Then pick a regular clue such as 3 + 2 under Add (answer 5). Click Activate (a) in the Buzzer controls. Tap BUZZ on iOS, then mark Right (z) in the browser and check the score. Return to the board with Next if needed. Click End Round and confirm.
> 4. If offered, click Set up category vote and Open vote with the two default candidates. Select one on iOS and tap Submit Vote before time expires. Check the receipt. In the browser resolve any tie, Confirm winners and Start round. If skipping the vote, click Start.
> 5. End the second round and confirm. At Final Jeffpardy press Space in the browser. For Number Patterns, enter 0 on iOS and tap Submit Wager. Check the lock and the browser’s submission list. Press Space to reveal the clue, then Space to start the timer. Enter 48 on iOS and tap Submit Response before time expires. Check for Response submitted and verify the answer at the browser tally.
> 6. For host review, tap Leave if still joined, return Home and repeat step 1. Before entering the lobby, find the QR marked Host only · Do not share. On a physical device choose Host a Game > Scan Host Code, allow camera access and scan it. Alternatively scan with Camera and choose Open in app. Keep the QR and display private. Enter the lobby and join as a guest through the player link in another browser tab. Repeat steps 3–5 with that web player. Check the private clue, answer and buzz winner on iOS. In Final, the private answer (48) should appear with the clue, never during wagering or on the shared clue screen.
> 7. Close the tabs when done. If the session expires, repeat step 1 to generate fresh codes.

### Private room supplement

**The custom path covers category votes only.** The owner must supply dedicated, non-expiring review access privately for a room with synthetic players and cleared content. Include any required sample QR or video through App Review. Verify access before appending the following to Review Notes with the exact room setup instructions and designated alias.

> For saved players and board voting, use the supplied review room. Prepare a six-category round followed by a six-category Super board. Turn off Save stats before entering the lobby. Enter the lobby, join from iOS with a team, choose Saved player, select the designated alias and tap Join Game. Start play and end round one. The board ballot opens automatically when available. Compare the two boards on iOS, select one and tap Submit Vote. Look for the receipt. Resolve any tie in the browser, click Confirm board and check the winning board on both screens before clicking Start round.

### Demo preflight

These steps were checked against the iOS and web source versions in the [privacy worksheet](readiness.md#privacy-worksheet-for-the-operator). Live gameplay and physical pairing still need rehearsal.

- [review-game.json](review-game.json) contains two rounds with six categories of five clues apiece and one Final clue. Use a fresh browser profile without stored access. Verify import and lobby access against the deployed service.
- Rehearse both paths with synthetic aliases, including denied camera permission, manual join, nearby discovery and a second device. Reconnect after voting and check the receipt. If the host sees “Board voting is unavailable,” troubleshoot the room before review.
- Test the in-app host scan and the Camera chooser separately. Check Open in browser, Open in app and the Open host scanner fallback. The exact `jeffpardy://host` shortcut should open only an idle scanner without supplying credentials. Confirm it leaves an active lobby or game alone. Check a long private answer, landscape layout and large text.
- In a separate synthetic game, use two players with distinct identities. Check that winner feedback goes to the matching participant. In the web host controls choose Scores, then Remove for a test player and confirm. Verify the removed client gets a notice, returns to code entry and stays out after foregrounding. Verify the other player remains connected.
- Test a fresh code in the same room and a switch to a different room. Check remembered choices against the [identity rules](readiness.md#privacy-worksheet-for-the-operator). Verify Guest works when roster lookup fails.
- Keep services available throughout review. Never use a personal session or publish host credentials.

## Release gates

Rechecked Apple’s SDK, screenshot and review note requirements on 2026-12-29. Revalidate on submission day.

1. Complete the [US and Canada checklist](readiness.md#us-and-canada-checklist) and resolve privacy, support and rights. Verify the correct app record and bundle, agreements, pricing and copyright holder/year. Claim only tested accessibility features.
2. Check [Apple's current upload requirements](https://developer.apple.com/news/upcoming-requirements/). The published floor is Xcode 26 with iOS/iPadOS 26 SDK or later. CI targets Xcode 27.2 and SDK 27.2. Keep iOS 17 minimum and both device families. Verify the selected release build reports 1.1 and a unique build number. The existing workflow sets the build from UTC automatically. TestFlight approval is separate.
3. Inspect the generated screenshots in `AppStore/screenshots/` against the actual build and [Apple specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/). Provide 1–10 in-use images per required size. Use iPhone Dynamic Island large (1320 × 2868) and iPad 13-inch (2064 × 2752). A medium iPhone set (1206 × 2622) is also available. Starting April 2027, Apple requires iPhone Duo screenshots for SDK 27.1+ builds. Add them if submitting then. The [nine captures per device](screenshots/) are named by model and screen. Suggested order is `player`, `join`, `saved`, `vote`, `winner`, `final`, `board`, `clue`, `host-final`. The static sample code and aliases are for pictures only. Use fresh lobby codes for review. Run `bash AppStore/capture.sh` from the repo root on a matching Xcode Mac to regenerate. It builds an unsigned temporary simulator copy with synthetic data and no live join. Check orientation, clipping, alerts, status bar and absence of personal data before use.
4. Confirm the app record supports [Public distribution](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/set-distribution-methods/). If an existing distribution method prevents public search, pause for owner review. Verify US and Canada availability only. Select [Manually release this version](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option/) and verify the setting. Check whether an earlier version is already live.
5. Submit the final build to App Review only with explicit approval. After approval, hold at Pending Developer Release until the owner separately authorizes release. Recheck availability before releasing.
6. After release, verify the public listing and follow the [website handoff](readiness.md#website-handoff) to link jeffpardy.net directly to the App Store product page.
