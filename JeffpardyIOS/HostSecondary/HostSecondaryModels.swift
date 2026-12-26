import UIKit

struct HostCategory: Codable, Equatable {
    let title: String
    let comment: String?
    let airDate: String?

    var formattedAirDate: String? {
        guard let airDate else {
            return nil
        }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let serverFormatter = DateFormatter()
        serverFormatter.locale = Locale(identifier: "en_US_POSIX")
        serverFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        serverFormatter.dateFormat = airDate.contains("T")
            ? "yyyy-MM-dd'T'HH:mm:ss"
            : "yyyy-MM-dd"
        let date = formatter.date(from: airDate)
            ?? ISO8601DateFormatter().date(from: airDate)
            ?? serverFormatter.date(from: airDate)
        guard let date else {
            return nil
        }

        let outputFormatter = DateFormatter()
        outputFormatter.locale = Locale(identifier: "en_US_POSIX")
        outputFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        outputFormatter.dateFormat = "M/d/yyyy"
        return outputFormatter.string(from: date)
    }
}

struct HostGameRound: Codable, Equatable {
    let id: Int
    let categories: [HostCategory]

    var name: String {
        switch id {
        case 0:
            "Jeffpardy"
        case 1:
            "Super Jeffpardy"
        default:
            "Final Jeffpardy"
        }
    }
}

struct HostClue: Codable, Equatable {
    let clue: String
    let question: String

    // The HTML importer can run the main run loop. Calling it in a SwiftUI
    // body can leave the old screen visible until another event invalidates it.
    @MainActor
    var plainText: HostClue {
        HostClue(clue: htmlToPlainText(clue), question: htmlToPlainText(question))
    }

    @MainActor
    private func htmlToPlainText(_ html: String) -> String {
        guard html.contains("<") || html.contains("&") else { return html }
        guard
            let data = html.data(using: .utf8),
            let attributed = try? NSAttributedString(
                data: data,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue,
                ],
                documentAttributes: nil
            )
        else {
            return html
        }

        return attributed.string
    }
}

enum HostDisplayState: Equatable {
    case waiting
    case round(HostGameRound)
    case clue(HostClue)
}
