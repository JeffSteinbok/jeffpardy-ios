# Submission holds

## US and Canada checklist

Owner direction confirmed for **Jeffpardy**, intended for **all ages**, with **public, searchable App Store distribution in the United States and Canada only**. These are preparation steps for a separately authorized submission. Distribution and availability guidance checked 2026-12-26.

- [ ] Verify Jeffpardy is available for the intended app record and applicable localizations. Document name and content rights separately. Determine whether any licenses or permissions apply in either market and obtain any required evidence. Confirm Canadian language, support and pricing needs.
- [ ] Under [App Availability](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-for-your-app-on-the-app-store/), choose **Specific Countries or Regions** and select only **United States** and **Canada**. Leave automatic inclusion of future storefronts off. Recheck both selections and all exclusions after App Review approval and before manual release. A live record with broader availability needs separate owner review before changing access.
- [ ] Complete Apple’s [age rating questionnaire](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/) against the selected build and reachable content, including archive and custom clues. Assess user-generated content, communication, web access, controls, mature themes, contests and simulated gambling. Check how point wagers work before answering. Review the calculated ratings for both markets and any higher minimum age in the terms.
- [ ] Keep product copy general. No Made for Kids selection or age override is authorized by the all-ages intent. Apple makes the Kids selection permanent after approval. Avoid child-directed marketing and numeric rating claims.
- [ ] Review [App Review Guidelines 1.3, 2.3.8 and 5.1.4](https://developer.apple.com/app-store/review/guidelines/) for minors. Determine what consent, parental safeguards, data minimization and deletion processes are needed for names, visible rosters, persistent IDs and saved results in both markets. Verify those protections in the service and policy before release.

## Website handoff

### Before merge and submission

**Hold merge, TestFlight rollout of this change and App Store submission.** On 2026-12-29 both proposed pages returned HTTP 404 to signed-out HTTPS GET requests. Review and deploy [the companion website change](https://github.com/JeffSteinbok/jeffpardy/pull/221) first. This branch adds a Privacy Policy link beneath the role choices on Home. See [App Review Guidelines §5.1.1](https://developer.apple.com/app-store/review/guidelines/#privacy) for the in-app and metadata requirements.

* Publish an accessible public policy at https://jeffpardy.net/ios/privacy covering the iOS app, game service and relevant providers. State operator and contact, data and sources, purposes, sharing and protections, retention and deletion periods including backups, consent withdrawal and requests, children's data practices and effective date. Validate against production before publication. Link it from support.
* Publish https://jeffpardy.net/ios/support with a monitored contact and applicable business contact details per [Apple's support URL requirements](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/). Include troubleshooting and a link to the policy. Suggested copy follows.

> **Joining a game** — Ask the host to keep the lobby open and share the player code. Tap Play a Game, type the six characters, tap Continue and enter your team. Choose Guest and enter an alias, or choose Saved player and select your own entry. If the roster fails, tap Retry or use Guest. Tap Join Game. If discovery fails, use the code over an internet connection.
>
> **Host display** — Create the game on another screen. Keep the private QR away from players. Tap Host a Game, then Scan Host Code. Allow camera access on a supported device. Alternatively scan with Camera and choose Open in app. If that fails, choose Open host scanner and rescan, or Open in browser. If scanning is disabled, check camera permission in Settings and device restrictions.
>
> **Getting help** — Include your app version, device model, OS version and the step that failed. Omit player details, game links, QR images and codes.

Check final responses and content in signed-out mobile Safari and from the in-app link on both device families. Check the link with VoiceOver and larger text. Verify TLS, successful page status, readable text, working contact channel and no authentication or redirect loop. The live association file listed `/player` and `/OpenHost` on 2026-12-29. Verify player and explicit host links on signed devices. The private QR chooser and both policy and support pages should stay in the browser.

### After public release

- [ ] Check that Jeffpardy appears in App Store search in both storefronts. Verify the listing against the app record, developer and icon. Allow time for availability to propagate.
- [ ] Copy the direct product link from the live App Store listing. Leave the link unset until verified. Test it with US and Canadian storefronts on iPhone and iPad.
- [ ] With website publishing approval, add the verified link to the iOS download area on jeffpardy.net. Label it “View Jeffpardy on the App Store” and state US and Canada availability. Keep any beta invitation separate. Recheck the published link from the website and ensure player links still open the game.

## Privacy worksheet for the operator

Source review covers iOS main at `ac33185` and [web main at be1e261](https://github.com/JeffSteinbok/jeffpardy/tree/be1e2614a8ac7b7d6dbd15c494b2fd90b63aec10/src). Production settings and retention remain unverified.

Use [Apple's collection definition and data types](https://developer.apple.com/app-store/app-privacy-details/). Check what remains accessible beyond servicing the real-time request, including provider logs. The following are candidates for investigation, not submitted answers.

| Source | Observed behavior | Confirm before labeling |
| --- | --- | --- |
| PlayerIdentityStore | UserDefaults stores one last join with an optional room UUID. Guest name and team text require a room ID. Saved choices store the roster UUID without the display name and require a fresh roster match in the same scope, including legacy unscoped rosters. Separate rejoin UUIDs are keyed by game code and optional roster UUID. Legacy text keys are removed on save. No expiry found for rejoin keys. The app manifest declares [CA92.1](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons) for app-only access. | Verify built manifest and all resolved SDK manifests/reasons. Local storage alone does not settle server disclosures. |
| PlayerViewModel and SignalR | Requests the roster by game code before joining (names, UUIDs and optional room ID header). Sends game code, team, guest name or roster ID, rejoin UUID, buzz times and handicap, category or board ballot, point wager, Final answer and elapsed response time. Names and teams appear to others. The client checks a server-assigned participant ID against the roster for registration and winner feedback, with a legacy fallback to the registration UUID. Host removal ends the live session. Confirm stored records and identifiers separately. | Check Name, User ID, Gameplay Content, Other User Content and Product Interaction for app functionality. Determine linkage per type including aliases and joinable identifiers. |
| Web service | The web host controller defaults Save stats to on. Room history can include guests as well as saved players. Review roster names/IDs, clues, timing, teams and rulings. See RoomHistory.cs and RoomHistoryStorage.cs. GameHub.cs logs game codes on errors and connection IDs on some dropped submissions. HostPage.tsx passes Final wagers and answers to debug logging. | Verify Save stats off vs on, production flags, host account relationships, history access, retention, logs, IP handling and analytics vendors. Separate web-only activity from native collection. Review Diagnostics, identifiers and analytics purposes as applicable. |
| Host and nearby | The in-app QR scan and explicit HTTPS handoff carry private game and host codes in the URL fragment. The app sends both to the service to connect. The scanner shortcut carries no codes. Multipeer Connectivity uses device names for peer display. The host advertises the public code and declines peer invitations. The player browses on opening Play. Share sheets use the public link. | Verify log redaction, nearby exposure, device-name handling and any persisted identifiers. |
| QR scanner | VisionKit detects QR payloads. The app consumes text for joining or host access. No camera-frame upload found in scanner code. | Confirm payload processing and any SDK collection. Camera permission alone does not establish photo collection. |

Have the operator document which records survive each session, who can retrieve them, how a guest can request deletion and what remains in backups. Check whether room rosters constitute accounts and whether in-app deletion applies. Reconcile the archive privacy report with the deployed backend and provider contracts. Verify tracking, cross-company sharing and consent requirements separately. Do not select Data Not Collected or assert no tracking based on the client alone.

## Owner decisions

* Confirm the app record and distribution history before following the [public release gates](README.md#release-gates). Provide dedicated non-expiring review access privately for every restricted feature and a monitored review contact. Keep the backend available. Rehearse the synthetic script on the selected build, including player and host QR paths, reconnect and confirmation on both screens.
* Review [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) 1.2, 2.1, 2.3, 4.1, 5.1 and 5.2. Document rights for the name, logo, presentation, game format, archived clues and responses, audio, art and any third-party services. Existing non-affiliation text and a source license do not establish those rights. Obtain evidence or replace/remove affected content before submission. The sample game does not resolve rights in other reachable games.
* Assess user-supplied names, custom clues and responses for moderation requirements. Verify filtering, reporting, blocking, timely response and published contact where applicable. Confirm point-only rules and absence or presence of prizes, payments and redeemable value.
* Confirm the existing `ITSAppUsesNonExemptEncryption=false` against the final binary including SignalR, system transport and nearby APIs. Follow [Apple's export compliance process](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/) and obtain any required documentation. No classification was changed here.
* Verify actual app record, signing and associated-domain entitlements, production availability, contact and legal details privately. Do not commit review credentials, private links or real player data.
