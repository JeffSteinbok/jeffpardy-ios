import XCTest
@testable import JeffpardyIOS

final class AppConfigurationTests: XCTestCase {
    func testHostSecondaryURL_CombinesUppercaseCodesInFragment() {
        let url = AppConfiguration.hostSecondaryURL(
            gameCode: "abc123",
            hostCode: "def456"
        )

        XCTAssertEqual(
            url?.absoluteString,
            "https://jeffpardy.net/HostSecondary#ABC123DEF456"
        )
    }

    func testGameCodeFromPlayerURL_ReturnsUppercaseCode() {
        let url = URL(string: "https://jeffpardy.net/player#abc123")!

        XCTAssertEqual(
            AppConfiguration.gameCode(fromPlayerURL: url),
            "ABC123"
        )
    }

    func testGameCodeFromPlayerURL_AcceptsLegacyHost() {
        let url = URL(string: "https://jeffpardy.azurewebsites.net/player#abc123")!

        XCTAssertEqual(
            AppConfiguration.gameCode(fromPlayerURL: url),
            "ABC123"
        )
    }

    func testGameCodeFromPlayerURL_RejectsHostSecondaryURL() {
        let url = URL(
            string: "https://jeffpardy.net/hostSecondary#ABC123DEF456"
        )!

        XCTAssertNil(AppConfiguration.gameCode(fromPlayerURL: url))
    }

    func testGameCodeFromPlayerURL_RejectsAnotherHost() {
        let url = URL(string: "https://example.com/player#ABC123")!

        XCTAssertNil(AppConfiguration.gameCode(fromPlayerURL: url))
    }

    func testPlayerURL_CreatesShareableUppercaseLink() {
        XCTAssertEqual(
            AppConfiguration.playerURL(gameCode: "abc123")?.absoluteString,
            "https://jeffpardy.net/player#ABC123"
        )
    }

    func testPlayerURL_RejectsInvalidCode() {
        XCTAssertNil(AppConfiguration.playerURL(gameCode: "ABC"))
        XCTAssertNil(AppConfiguration.playerURL(gameCode: "ABC!23"))
    }

    func testRecognizedHosts_IncludeCurrentAndLegacyDomains() {
        XCTAssertEqual(
            AppConfiguration.recognizedHosts,
            ["jeffpardy.net", "jeffpardy.azurewebsites.net"]
        )
    }

    func testIsRecognizedHost_IsCaseInsensitiveAndRejectsOthers() {
        XCTAssertTrue(AppConfiguration.isRecognizedHost("JeffPardy.NET"))
        XCTAssertTrue(AppConfiguration.isRecognizedHost("JEFFPARDY.AZUREWEBSITES.NET"))
        XCTAssertFalse(AppConfiguration.isRecognizedHost("example.com"))
        XCTAssertFalse(AppConfiguration.isRecognizedHost(nil))
    }
}

final class HostPairingTests: XCTestCase {
    func testExplicitHostLinkPreservesBothCodesOnEitherAssociatedDomain() throws {
        for domain in AppConfiguration.recognizedHosts {
            let url = try XCTUnwrap(URL(string: "https://\(domain)/OpenHost#abc123def456"))
            let pairing = try XCTUnwrap(HostPairing(universalLink: url))
            XCTAssertEqual(pairing.gameCode, "ABC123")
            XCTAssertEqual(pairing.hostCode, "DEF456")
            XCTAssertNil(AppConfiguration.gameCode(fromPlayerURL: url))
            XCTAssertFalse(try XCTUnwrap(AppConfiguration.playerURL(gameCode: pairing.gameCode))
                .absoluteString.contains(pairing.hostCode))
        }
    }

    func testChooserAndLegacyQRStayDirectOnlyWhenScanned() throws {
        for path in ["hostSecondary?join", "HostSecondary"] {
            let url = try XCTUnwrap(URL(string: "https://jeffpardy.net/\(path)#abc123def456"))
            XCTAssertNil(HostPairing(universalLink: url))
            let pairing = try XCTUnwrap(HostPairing(scan: url))
            XCTAssertEqual(pairing.gameCode, "ABC123")
            XCTAssertEqual(pairing.hostCode, "DEF456")
        }
    }

    func testHostHandoffRejectsOtherOriginsAndMalformedPairings() throws {
        for value in [
            "http://jeffpardy.net/OpenHost#ABC123DEF456",
            "jeffpardy://host#ABC123DEF456",
            "https://example.com/OpenHost#ABC123DEF456",
            "https://user@jeffpardy.net/OpenHost#ABC123DEF456",
            "https://jeffpardy.net:8443/OpenHost#ABC123DEF456",
            "https://jeffpardy.net/OpenHost?code=ABC123DEF456",
            "https://jeffpardy.net/OpenHost?join#ABC123DEF456",
            "https://jeffpardy.net/OpenHost#ABC123",
            "https://jeffpardy.net/OpenHost#ABC123DEF45!",
            "https://jeffpardy.net/player#ABC123DEF456"
        ] {
            XCTAssertNil(HostPairing(universalLink: try XCTUnwrap(URL(string: value))))
        }
    }
}
