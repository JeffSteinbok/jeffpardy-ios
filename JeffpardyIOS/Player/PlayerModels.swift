import Foundation

struct SavedPlayer: Decodable, Identifiable, Equatable {
    let id: UUID
    let name: String
}

struct Player: Decodable, Equatable {
    let team: String
    let name: String
    let connectionId: String
    let playerId: String?

    func matches(participantID: String?) -> Bool {
        guard let participantID else { return false }
        return playerId == participantID
    }
}

struct Team: Decodable, Equatable {
    let name: String
    let players: [Player]
}

struct BuzzerAttempt: Decodable {
    let player: Player
    let time: Int
}

// New servers privately confirm the public slot. Legacy servers put the
// original registration ID in the roster. Never infer identity from a name.
final class PlayerRegistration {
    var slot: String?
    var roster: [String: Team] = [:]

    func verifiedID(legacyID: String) -> String? {
        let expected = slot ?? legacyID
        guard UUID(uuidString: expected) != nil else { return nil }
        return roster.values.contains { team in
            team.players.contains { $0.matches(participantID: expected) }
        } ? expected : nil
    }
}

enum PlayerConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case reconnecting

    var label: String {
        switch self {
        case .disconnected: "Disconnected"
        case .connecting: "Connecting"
        case .connected: "Connected"
        case .reconnecting: "Reconnecting"
        }
    }
}

enum BuzzerState: Equatable {
    case inactive
    case ready
    case submitted(reactionTime: Int)
    case locked
    case winner(name: String, team: String, reactionTime: Int)

    var label: String {
        switch self {
        case .inactive:
            "WAIT"
        case .ready:
            "BUZZ"
        case let .submitted(reactionTime):
            "\(reactionTime) ms"
        case .locked:
            "LOCKED"
        case let .winner(name, _, _):
            name
        }
    }

}

enum FinalJeffpardyPhase: Equatable {
    case inactive
    case wager
    case response
    case ended
}

struct CategoryPollState: Decodable {
    static let version = 1

    let version: Int
    let poll: CategoryPoll?

    private enum CodingKeys: String, CodingKey {
        case version, poll
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        poll = version == Self.version
            ? try container.decodeIfPresent(CategoryPoll.self, forKey: .poll)
            : nil
    }
}

struct CategoryPoll: Decodable, Identifiable {
    enum Status: String, Decodable {
        case open, closed, confirmed
    }

    struct Option: Decodable, Identifiable {
        let id: String
        let title: String
        let titles: [String]?
    }

    let id: UUID
    let status: Status
    let remainingMilliseconds: Int
    let winnerSlots: Int?
    let options: [Option]
    let canVote: Bool
    let acceptedOptionId: String?
    let winnerIds: [String]?

    // v1 also serves category-only polls. Their title may itself contain bullets.
    var isBoardVote: Bool {
        winnerSlots == 1 && options.count == 2 && options.allSatisfy { $0.titles?.count == 6 }
    }

    func label(for optionID: String) -> String? {
        guard let index = options.firstIndex(where: { $0.id == optionID }) else { return nil }
        return isBoardVote ? "Board \(index + 1)" : options[index].title
    }

    func title(for optionID: String) -> String? {
        options.first { $0.id == optionID }?.title
    }

    func canSubmit(at instant: ContinuousClock.Instant, deadline: ContinuousClock.Instant) -> Bool {
        status == .open && instant < deadline && canVote && acceptedOptionId == nil
    }
}

struct CategoryBallotResult: Decodable {
    let status: String
    let state: CategoryPollState
}

struct JoinDraft {
    enum Mode { case guest, saved }
    enum RosterState { case loading, ready, unavailable }

    var mode: Mode = .guest { didSet { modeChosen = true } }
    var guestName = "" { didSet { modeChosen = true } }
    var team = ""
    var savedID: UUID?
    private(set) var players: [SavedPlayer] = []
    private(set) var rosterState: RosterState = .loading
    private(set) var roomID: UUID?
    private var previous: PlayerIdentityStore.LastJoin?
    private var modeChosen = false

    init(previous: PlayerIdentityStore.LastJoin? = nil) {
        self.previous = previous
    }

    var selectedPlayer: SavedPlayer? {
        guard mode == .saved, rosterState == .ready else { return nil }
        return players.first { $0.id == savedID }
    }

    var identity: PlayerIdentityStore.LastJoin.Identity? {
        switch mode {
        case .guest:
            let name = guestName.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? nil : .guest(name)
        case .saved:
            return selectedPlayer.map { .saved($0.id) }
        }
    }

    mutating func startLoading() {
        rosterState = .loading
    }

    mutating func finishLoading(_ roster: [SavedPlayer]?, roomID: UUID? = nil) {
        if self.roomID != roomID, self.roomID != nil || savedID != nil {
            // A reconnected lobby lost or changed its scope.
            self = JoinDraft()
        }
        self.roomID = roomID
        players = roster ?? []
        rosterState = roster == nil ? .unavailable : .ready
        guard roster != nil, let previous else { return }
        self.previous = nil
        guard previous.roomID == roomID else { return }

        switch previous.identity {
        case .guest(let name):
            guard roomID != nil, !modeChosen else { return }
            guestName = name
        case .saved(let id):
            // Legacy lobbies share one persistent roster. Require the exact
            // UUID on this fresh response, even if the game code is unchanged.
            guard players.contains(where: { $0.id == id }) else {
                if roomID != nil, !modeChosen {
                    mode = .saved
                    savedID = id  // Show the missing-player notice, never a valid selection.
                }
                return
            }
            savedID = id
            guard !modeChosen else { return }
            mode = .saved
        }
        if roomID != nil, team.isEmpty { team = previous.team }
    }
}

struct LobbyRoster {
    let players: [SavedPlayer]
    let roomID: UUID?

    init?(players: [SavedPlayer], roomHeader: String?) {
        let emptyID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
        guard Set(players.map(\.id)).count == players.count,
              players.allSatisfy({ $0.id != emptyID && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { return nil }
        self.players = players
        if let roomHeader {
            guard let id = UUID(uuidString: roomHeader), id != emptyID else { return nil }
            roomID = id
        } else {
            roomID = nil
        }
    }
}
