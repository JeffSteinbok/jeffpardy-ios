import Foundation

struct PlayerIdentityStore {
    // Game codes can be reused. Only the lobby can establish a room scope.
    // Retain only the last join and never store the saved player's display name.
    struct LastJoin: Codable, Equatable {
        enum Identity: Codable, Equatable {
            case guest(String)
            case saved(UUID)
        }

        let roomID: UUID?
        let team: String
        let identity: Identity
    }

    private let lastJoinKey = "jeffpardy.lastJoin"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func playerID(for gameCode: String, rosterID: UUID? = nil) -> String {
        // The server associates a roster entry with a player ID for the life of the game.
        // Keep the guest key unchanged and isolate different players sharing this device.
        let suffix = rosterID.map { "." + $0.uuidString } ?? ""
        let key = "jeffpardy.playerId.\(gameCode.uppercased())\(suffix)"
        if let existingID = defaults.string(forKey: key) {
            return existingID
        }

        let playerID = UUID().uuidString
        defaults.set(playerID, forKey: key)
        return playerID
    }

    var lastJoin: LastJoin? {
        guard let data = defaults.data(forKey: lastJoinKey) else { return nil }
        return try? JSONDecoder().decode(LastJoin.self, from: data)
    }

    func saveJoin(roomID: UUID?, team: String, identity: LastJoin.Identity) {
        // Without a room ID there is no safe way to reuse free-form text.
        let remembered: LastJoin.Identity
        if roomID == nil, case .guest = identity {
            remembered = .guest("")
        } else {
            remembered = identity
        }
        let join = LastJoin(roomID: roomID, team: roomID == nil ? "" : team, identity: remembered)
        defaults.set(try? JSONEncoder().encode(join), forKey: lastJoinKey)
        // Retire the former unscoped guest defaults.
        defaults.removeObject(forKey: "jeffpardy.lastPlayerName")
        defaults.removeObject(forKey: "jeffpardy.lastTeamName")
    }
}
