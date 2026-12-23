import Foundation

struct SavedPlayer: Decodable, Identifiable, Equatable {
    let id: UUID
    let name: String
}

struct Player: Codable, Equatable {
    let team: String
    let name: String
    let connectionId: String
}

struct Team: Codable, Equatable {
    let name: String
    let players: [Player]
}

struct BuzzerAttempt: Codable {
    let player: Player
    let time: Int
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
