import Foundation

enum AppConfiguration {
    static var baseURL: URL {
        guard
            let value = Bundle.main.object(forInfoDictionaryKey: "JEFFPARDY_BASE_URL") as? String,
            let url = URL(string: value),
            let scheme = url.scheme,
            ["http", "https"].contains(scheme.lowercased())
        else {
            preconditionFailure("JEFFPARDY_BASE_URL must be a valid HTTP or HTTPS URL")
        }

        return url
    }

    /// Hosts the site used to live on. Links shared before the move still open the app.
    static var legacyHosts: [String] {
        Bundle.main.object(forInfoDictionaryKey: "JEFFPARDY_LEGACY_HOSTS") as? [String] ?? []
    }

    /// Every host whose links this app treats as its own: the current site plus retired domains.
    static var recognizedHosts: [String] {
        guard let host = baseURL.host else {
            return legacyHosts
        }

        return [host] + legacyHosts.filter { $0.caseInsensitiveCompare(host) != .orderedSame }
    }

    static func isRecognizedHost(_ host: String?) -> Bool {
        guard let host else {
            return false
        }

        return recognizedHosts.contains { $0.caseInsensitiveCompare(host) == .orderedSame }
    }

    // Custom schemes can be claimed by other apps. Never accept a payload,
    // including encoded variants or empty query and fragment delimiters.
    static func shouldOpenHostScanner(_ url: URL, sessionActive: Bool) -> Bool {
        !sessionActive && url.absoluteString == "jeffpardy://host"
    }

    static func rosterURL(gameCode: String) -> URL {
        baseURL.appending(path: "api/RoomHistory/Lobby")
            .appending(component: gameCode.uppercased())
            .appending(path: "Roster")
    }

    static var hubURL: URL {
        baseURL.appending(path: "hub/game")
    }

    static func hostSecondaryURL(gameCode: String, hostCode: String) -> URL? {
        guard
            let url = URL(
                string: "HostSecondary#\(gameCode.uppercased())\(hostCode.uppercased())",
                relativeTo: baseURL
            )
        else {
            return nil
        }

        return url.absoluteURL
    }

    static func gameCode(fromPlayerURL url: URL) -> String? {
        guard
            ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
            isRecognizedHost(url.host),
            url.path.lowercased() == "/player",
            let fragment = url.fragment,
            fragment.count == 6,
            fragment.allSatisfy({ $0.isLetter || $0.isNumber })
        else {
            return nil
        }

        return fragment.uppercased()
    }

    static func playerURL(gameCode: String) -> URL? {
        let normalizedCode = gameCode.uppercased()
        guard
            normalizedCode.count == 6,
            normalizedCode.allSatisfy({ $0.isLetter || $0.isNumber }),
            let url = URL(
                string: "player#\(normalizedCode)",
                relativeTo: baseURL
            )
        else {
            return nil
        }

        return url.absoluteURL
    }
}

/// The chooser stays on the web. Only its explicit HTTPS handoff can pair
/// the app externally. A scan inside the app already expresses that intent.
struct HostPairing: Equatable {
    let gameCode: String
    let hostCode: String

    init?(universalLink url: URL) {
        guard url.scheme?.lowercased() == "https", url.path == "/OpenHost",
              url.port == nil, url.query == nil else { return nil }
        self.init(validating: url)
    }

    init?(scan url: URL) {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.path.lowercased() == "/hostsecondary" else { return nil }
        self.init(validating: url)
    }

    private init?(validating url: URL) {
        guard AppConfiguration.isRecognizedHost(url.host),
              url.user == nil, url.password == nil,
              let fragment = url.fragment, fragment.utf8.count == 12,
              fragment.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) })
        else { return nil }
        gameCode = String(fragment.prefix(6)).uppercased()
        hostCode = String(fragment.suffix(6)).uppercased()
    }
}
