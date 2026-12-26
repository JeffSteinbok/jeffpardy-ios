import Foundation

struct PlayerIdentityStore {
    // The public lobby exposes a game code and roster UUIDs, but no stable room ID.
    // Retain only the last join and never store the saved player's display name.
    struct LastJoin: Codable, Equatable {
        enum Identity: Codable, Equatable {
            case guest(String)
            case saved(UUID)
        }

        let code: String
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

    func lastJoin(for code: String) -> LastJoin? {
        guard let data = defaults.data(forKey: lastJoinKey),
              let join = try? JSONDecoder().decode(LastJoin.self, from: data),
              join.code == code.uppercased() else { return nil }
        return join
    }

    func saveJoin(code: String, team: String, identity: LastJoin.Identity) {
        let join = LastJoin(code: code.uppercased(), team: team, identity: identity)
        defaults.set(try? JSONEncoder().encode(join), forKey: lastJoinKey)
        // Retire the former unscoped guest defaults.
        defaults.removeObject(forKey: "jeffpardy.lastPlayerName")
        defaults.removeObject(forKey: "jeffpardy.lastTeamName")
    }
}
