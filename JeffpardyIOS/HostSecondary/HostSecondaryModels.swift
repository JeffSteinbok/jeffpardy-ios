import Foundation
import libxml2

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

    var plainText: HostClue {
        HostClue(clue: htmlToPlainText(clue), question: htmlToPlainText(question))
    }

    // The attributed-string HTML importer can block the main thread and spin
    // its run loop during reveal. Parse only text, without a web renderer.
    private func htmlToPlainText(_ html: String) -> String {
        guard html.contains("<") || html.contains("&") else { return html }
        let fragment = html.replacingOccurrences(
            of: #"<(?![a-zA-Z/!])"#, with: "&lt;", options: .regularExpression
        )
        let body = "<body>\(fragment)</body>"
        let options = HTML_PARSE_NONET.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue
        guard let length = Int32(exactly: body.utf8.count),
              let document = htmlReadMemory(body, length, nil, "UTF-8", Int32(options))
        else { return html }
        defer { xmlFreeDoc(document) }

        var result = ""
        func appendText(_ first: xmlNodePtr?) {
            var node = first
            while let current = node {
                let item = current.pointee
                node = item.next
                if item.type == XML_TEXT_NODE, let text = item.content {
                    result += String(cString: text)
                } else if item.type == XML_ELEMENT_NODE {
                    switch String(cString: item.name) {
                    case "br": result += "\n"
                    case "script", "style", "template": continue
                    default: appendText(item.children)
                    }
                }
            }
        }
        appendText(xmlDocGetRootElement(document))
        return result
    }
}

enum HostDisplayState: Equatable {
    case waiting
    case round(HostGameRound)
    case clue(HostClue)
}
