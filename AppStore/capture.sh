#!/bin/bash
# Run from the repo root on a Mac with the CI iOS simulator runtime.
set -euo pipefail
out="$PWD/AppStore/screenshots"
mkdir -p "$out"
work=$(mktemp -d)
device=
cleanup() {
    if [[ -n "$device" ]]; then xcrun simctl delete "$device" || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
cp -R JeffpardyIOS JeffpardyIOS.xcodeproj JeffpardyIOSTests "$work/"
cd "$work"

# Seed the real screens only in the disposable simulator source copy.
# shellcheck disable=SC2016
python3 -c '
from pathlib import Path
def replace(file, old, new):
    path = Path("JeffpardyIOS", file + ".swift")
    s = path.read_text()
    assert s.count(old) == 1, old
    path.write_text(s.replace(old, new))

replace("App/RootView", "destination = AppDestination.chooser", """destination: AppDestination = ProcessInfo.processInfo.arguments.contains("host") ? .hostScanner : .player""")
replace("Player/PlayerView", "nearbyBrowser.start()", "// Offline fixture")
replace("Player/PlayerView", "await viewModel.resumeConnection()", "return")
replace("Player/PlayerView", "var hasSelectedGame = false", """var hasSelectedGame = ProcessInfo.processInfo.arguments.contains { ["join", "saved"].contains($0) }""")
replace("Player/PlayerView", "await viewModel.loadSavedPlayers()\n            }", "return\n            }")
replace("Player/PlayerViewModel", "self.identityStore = identityStore", """
        self.identityStore = identityStore
        let args = ProcessInfo.processInfo.arguments
        team = "Orbit"
        gameCode = "DEMO42"
        connectionState = .connected
        draft.guestName = "Comet"
        if args.contains("join") {
            draft.finishLoading([])
            return
        }
        if args.contains("saved") {
            let player = SavedPlayer(id: UUID(), name: "Comet")
            draft.finishLoading([player], roomID: UUID())
            draft.mode = .saved
            draft.savedID = player.id
            return
        }
        isJoined = true
        buzzerState = .ready
        scores = ["Orbit": 1200, "Nova": 800, "Lunar": 600]
        for (team, alias) in [("Orbit", "Comet"), ("Nova", "Vega"), ("Lunar", "Eclipse")] {
            teams[team] = Team(name: team, players: [Player(team: team, name: alias, connectionId: "")])
        }
        if args.contains("final") {
            finalPhase = .response
            finalMaxWager = 1200
            finalWager = 400
            finalResponse = "What is 48?"
        }
        if args.contains("vote") || args.contains("winner") {
            let confirmed = args.contains("winner")
            let options = [
                CategoryPoll.Option(id: "0", title: "Sky", titles: [
                    "Night Sky", "Over the Rainbow", "Beyond the Asteroid Belt",
                    "Tiny Tools", "Wild Wings", "Under Ice"
                ]),
                CategoryPoll.Option(id: "1", title: "Sea", titles: [
                    "Ocean Currents", "Around the World",
                    "Tide Pools", "City Lights", "At the Helm", "Reef Life"
                ])
            ]
            categoryPoll = CategoryPoll(
                id: UUID(), status: confirmed ? .confirmed : .open, remainingMilliseconds: 20000,
                winnerSlots: 1, options: options, canVote: true, acceptedOptionId: confirmed ? "1" : nil,
                winnerIds: confirmed ? ["1"] : nil
            )
            categoryPollDeadline = .now.advanced(by: .seconds(20))
        }""")
replace("HostSecondary/HostSecondaryView", "var gameCode = \"\"", "var gameCode = \"DEMO42\"")
replace("HostSecondary/HostSecondaryViewModel", "self.hubURL = hubURL", """
        self.hubURL = hubURL
        connectionState = .connected
        if ProcessInfo.processInfo.arguments.contains("host-final") {
            isFinalRound = true
            displayState = .clue(HostClue(clue: "What comes next if we keep doubling? 3, 6, 12, 24, …", question: "48"))
        } else if ProcessInfo.processInfo.arguments.contains("board") {
            let titles = ["Night Sky", "At Sea", "City Lights", "Tiny Tools", "Wild Wings", "Under Ice"]
            displayState = .round(HostGameRound(id: 0, categories: titles.map {
                HostCategory(title: $0, comment: nil, airDate: nil)
            }))
        } else {
            displayState = .clue(HostClue(clue: "On a map of our solar system, this ringed planet sits between Jupiter and Uranus.", question: "Saturn"))
            topBuzzers = [BuzzerAttempt(player: Player(team: "Orbit", name: "Comet", connectionId: ""), time: 312)]
        }""")
'
xcodebuild -quiet build -project JeffpardyIOS.xcodeproj -scheme JeffpardyIOS \
    -configuration Debug -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$work/build" CODE_SIGNING_ALLOWED=NO
app="$work/build/Build/Products/Debug-iphonesimulator/JeffpardyIOS.app"
plutil -lint "$app/PrivacyInfo.xcprivacy"
runtime="com.apple.CoreSimulator.SimRuntime.iOS-$(xcrun --sdk iphonesimulator --show-sdk-version | tr . -)"
if [[ $# -eq 0 ]]; then set -- iPhone-17 iPhone-17-Pro-Max iPad-Pro-13-inch-M4; fi
for model in "$@"; do
    type="com.apple.CoreSimulator.SimDeviceType.$model"
    case "$model" in
        iPhone-17) size=1206x2622 ;;
        iPhone-17-Pro-Max) size=1320x2868 ;;
        iPad-Pro-13-inch-M4)
            size=2064x2752
            # Some runtimes distinguish iPads with different RAM capacities.
            type=$(xcrun simctl list devicetypes | grep -o "${type}[^)]*" | head -1)
            ;;
        *) echo "Unsupported simulator: $model" >&2; exit 1 ;;
    esac
    device=$(xcrun simctl create "Store-$model" "$type" "$runtime")
    xcrun simctl bootstatus "$device" -b
    xcrun simctl install "$device" "$app"
    xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100
    for screen in join saved player vote winner final board clue host-final; do
        role=player
        if [[ $screen == board || $screen == clue || $screen == host-final ]]; then role=host; fi
        xcrun simctl launch --terminate-running-process "$device" net.steinbok.Jeffpardy "$role" "$screen"
        sleep 7
        file="$work/$model-$screen.png"
        xcrun simctl io "$device" screenshot "$file"
        actual=$(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixelWidth:/{w=$2} /pixelHeight:/{print w "x" $2}')
        if [[ "$actual" != "$size" ]]; then
            echo "$model produced $actual, expected $size" >&2
            exit 1
        fi
        sips -s format jpeg -s formatOptions 95 "$file" --out "$out/$model-$screen.jpg"
    done
    xcrun simctl delete "$device"
    device=
done
