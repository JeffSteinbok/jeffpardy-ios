import XCTest
@testable import JeffpardyIOS

final class PlayerIdentityStoreTests: XCTestCase {
    private let suiteName = "com.jeffsteinbok.jeffpardy.tests.PlayerIdentityStore"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testAppDeclaresLocalUserDefaultsAccess() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(
            from: Data(contentsOf: url), options: [], format: nil
        )
        let manifest = try XCTUnwrap(plist as? [String: Any])
        let entries = try XCTUnwrap(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let entry = try XCTUnwrap(entries.first {
            $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults"
        })
        let reasons = try XCTUnwrap(entry["NSPrivacyAccessedAPITypeReasons"] as? [String])
        XCTAssertTrue(reasons.contains("CA92.1"))
    }

    func testPlayerID_IsStableAndGameCodeIsCaseInsensitive() {
        let store = PlayerIdentityStore(defaults: defaults)

        let firstID = store.playerID(for: "abc123")
        let secondID = store.playerID(for: "ABC123")

        XCTAssertEqual(firstID, secondID)
    }

    func testSavedPlayerReclaimsSameSlotWithoutOverwritingGuestOrAnotherPlayer() {
        let store = PlayerIdentityStore(defaults: defaults)
        let rosterID = UUID()
        let guest = store.playerID(for: "DEMO42")
        let saved = store.playerID(for: "DEMO42", rosterID: rosterID)
        XCTAssertNotEqual(saved, guest)
        XCTAssertNotEqual(saved, store.playerID(for: "DEMO42", rosterID: UUID()))
        XCTAssertEqual(saved, PlayerIdentityStore(defaults: defaults).playerID(for: "demo42", rosterID: rosterID))
        XCTAssertEqual(guest, store.playerID(for: "demo42"))
    }

    func testPlayerID_IsDifferentForEachGame() {
        let store = PlayerIdentityStore(defaults: defaults)

        XCTAssertNotEqual(
            store.playerID(for: "ABC123"),
            store.playerID(for: "XYZ789")
        )
    }

    func testLastPlayerProfilePersistsAcrossStoreInstances() {
        let store = PlayerIdentityStore(defaults: defaults)
        store.savePlayer(name: "Jeff", team: "Champions")

        let restoredStore = PlayerIdentityStore(defaults: defaults)

        XCTAssertEqual(restoredStore.lastPlayerName, "Jeff")
        XCTAssertEqual(restoredStore.lastTeamName, "Champions")
    }
}
