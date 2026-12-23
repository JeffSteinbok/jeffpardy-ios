import Foundation

struct PlayerSnapshot: Decodable {
    let view: PlayerProjection?
    let media: PlayerCue?
    let serverNow: Int64?
    let scores: [String: Int]?
    let active, locked: Bool
    let elapsed: Int64
    let winner: Player?
    let winningTime: Int?
    let wagered, answered: Bool?
    let finalElapsed: Int64?
}

struct PlayerProjection: Decodable {
    struct Column: Decodable {
        let title: String
        let values: [Int?]
    }

    let revision: Int64
    let phase: String
    let round: Int
    let dailyDouble: Bool?
    let remainingMs: Int64?
    let board: [Column]?
    let category, team: String?
    let value: Int?
    let correct: Bool?
    private let clue, answer: String?

    // Render literal text only. Never interpret server markup as links or remote resources.
    var publicClue: String? {
        guard ["Clue", "Question", "FinalClue", "FinalTally"].contains(phase) else { return nil }
        return clue.map(Self.plainText)
    }

    var publicAnswer: String? {
        phase == "Question" ? answer.map(Self.plainText) : nil
    }

    private static func plainText(_ text: String) -> String {
        text.replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "</?[a-zA-Z][^>]*>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
}

struct PlayerCue: Decodable {
    let revision: Int64
    let cue: String?
    let startedAt, elapsedMs, durationMs: Int64

    func asset(at hub: URL) -> URL? {
        guard let cue else { return nil }
        switch cue {
        case "intro": return URL(string: "/IntroVideo.mp4", relativeTo: hub)?.absoluteURL
        case "boardFill", "dailyDouble", "times-up", "finalJeffpardyReveal", "finalJeopardy":
            return URL(string: "/sounds/\(cue).mp3", relativeTo: hub)?.absoluteURL
        default: return nil
        }
    }
}

extension Duration {
    var millisecondsValue: Int64 {
        components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000
    }
}

// Exists only after playerSync. A new registration starts with neither revision.
struct PlayerFeed {
    private let serverNow: Int64?
    private let syncedAt: ContinuousClock.Instant
    private(set) var view: PlayerProjection?
    private(set) var deadline: ContinuousClock.Instant?
    private(set) var mediaRevision: Int64?

    init(serverNow: Int64?, now: ContinuousClock.Instant = .now) {
        self.serverNow = serverNow
        syncedAt = now
    }

    mutating func receive(_ next: PlayerProjection, now: ContinuousClock.Instant = .now) {
        if let view, next.revision <= view.revision { return }
        view = next
        deadline = nil
        if ["Clue", "FinalClue"].contains(next.phase), let ms = next.remainingMs, ms > 0 {
            deadline = now + .milliseconds(min(ms, 60_000))
        }
    }

    mutating func stopClock() { deadline = nil }

    mutating func accept(_ event: PlayerCue) -> Bool {
        if let mediaRevision, event.revision <= mediaRevision { return false }
        mediaRevision = event.revision
        return true
    }

    func offset(for event: PlayerCue, now: ContinuousClock.Instant = .now) -> Int64? {
        guard let serverNow, serverNow > 0, event.startedAt > 0,
              (1...60_000).contains(event.durationMs) else { return nil }
        let age = serverNow - event.startedAt
        guard age < event.durationMs else { return nil }
        let offset = max(0, event.elapsedMs, age + syncedAt.duration(to: now).millisecondsValue)
        return offset < event.durationMs ? offset : nil
    }
}
