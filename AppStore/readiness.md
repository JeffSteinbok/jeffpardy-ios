# Submission holds

## Website handoff

On 2026-12-23, unauthenticated HTTPS GET requests to both proposed pages returned HTTP 404. TestFlight omits these broken links. **Hold App Store submission** until both routes work and the approved privacy link is accessible in the app. Use the same canonical path in the app and metadata. No website changes are included.

* Publish an accessible public policy at https://jeffpardy.net/privacy covering the iOS app, game service and relevant providers. State operator and contact, data and sources, purposes, sharing and protections, retention and deletion periods including backups, consent withdrawal and requests, children's data practices and effective date. Validate against production before publication. Link it from support.
* Publish https://jeffpardy.net/support with a monitored contact and applicable business contact details per [Apple's support URL requirements](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/). Include troubleshooting and a link to the policy. Suggested copy follows.

> **Joining a game** — Ask the host to keep the lobby open and share the player code. Tap Play a Game, type the six characters, tap Continue and enter your player and team names. Use an alias. If discovery fails, use the code over an internet connection.
>
> **Host display** — Create the game on another screen. Keep the private QR away from players. Tap Host a Game, then Scan Host Code. Allow camera access on a supported device. If scanning is disabled, check camera permission in Settings and device restrictions.
>
> **Getting help** — Include your app version, device model, OS version and the step that failed. Omit player details, game links, QR images and codes.

Check final responses and content in signed-out mobile Safari and from the in-app link on both device families. Verify TLS, successful page status, readable text, working contact channel and no authentication or redirect loop. Verify associated domains still open player links without intercepting these pages.

## Privacy worksheet for the operator

Use [Apple's collection definition and data types](https://developer.apple.com/app-store/app-privacy-details/). Check what remains accessible beyond servicing the real-time request, including provider logs. The following are candidates for investigation, not submitted answers.

| Source | Observed behavior | Confirm before labeling |
| --- | --- | --- |
| PlayerIdentityStore | Local UserDefaults saves last player/team strings and a per-game UUID for rejoin. Saved players use distinct keys containing their roster UUIDs. The app manifest declares [CA92.1](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons) for app-only access. | Verify built manifest and all resolved SDK manifests/reasons. Local storage alone does not settle server disclosures. |
| PlayerViewModel and SignalR | Fetches the room roster when available. Sends game code, team, name or saved roster ID, a durable player UUID, buzzes, category ballot, point wager and final answer. Names and teams appear to others. | Check Name, User ID, Gameplay Content, Other User Content and Product Interaction for app functionality. Determine linkage per type including aliases and joinable identifiers. |
| Web service | Backend supports optional room storage with roster names/IDs, clues, timing, teams and rulings. Host page includes telemetry code. | Verify production flags, host account relationships, history access, retention, logs, IP handling and analytics vendors. Separate web-only activity from native collection. Review Diagnostics, identifiers and analytics purposes as applicable. |
| Host and nearby | Private credentials go to the service for display. Discovery uses Multipeer Connectivity with a device display name and public game code. Share sheets use the public link. | Verify log redaction, nearby exposure, device-name handling and any persisted identifiers. |
| QR scanner | VisionKit detects QR payloads. The app consumes text for joining or host access. No camera-frame upload found in scanner code. | Confirm payload processing and any SDK collection. Camera permission alone does not establish photo collection. |

Reconcile the archive privacy report with the deployed backend and provider contracts. Verify tracking, cross-company sharing and consent requirements separately. Do not select Data Not Collected or assert no tracking based on the client alone.

## Owner decisions

* Review [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) 1.2, 2.1, 2.3, 4.1, 5.1 and 5.2. Document rights for the name, logo, presentation, game format, archived clues and responses, audio, art and any third-party services. Existing non-affiliation text and a source license do not establish those rights. Obtain evidence or replace/remove affected content before submission. The sample game does not resolve rights in other reachable games.
* Assess user-supplied names, custom clues and responses for moderation requirements. Verify filtering, reporting, blocking, timely response and published contact where applicable. Confirm audience age, safeguards, point-only rules and absence or presence of prizes, payments and redeemable value.
* Confirm the existing `ITSAppUsesNonExemptEncryption=false` against the final binary including SignalR, system transport and nearby APIs. Follow [Apple's export compliance process](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/) and obtain any required documentation. No classification was changed here.
* Verify actual app record, signing and associated-domain entitlements, production availability, contact and legal details privately. Do not commit review credentials, private links or real player data.
