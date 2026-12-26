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

    func testGuestRelaunchOnlyRestoresSameGame() {
        let store = PlayerIdentityStore(defaults: defaults)
        store.saveJoin(code: "demo42", team: "Comets", identity: .guest("River"))

        let relaunched = PlayerIdentityStore(defaults: defaults)
        let previous = relaunched.lastJoin(for: "DEMO42")
        XCTAssertEqual(previous?.team, "Comets")
        XCTAssertEqual(JoinDraft(previous: previous).identity, .guest("River"))
        XCTAssertNil(relaunched.lastJoin(for: "NEXT42"))
    }

    func testSavedRelaunchRequiresFreshUUIDAndUsesCurrentDisplayName() {
        let id = UUID()
        let store = PlayerIdentityStore(defaults: defaults)
        store.saveJoin(code: "DEMO42", team: "Comets", identity: .saved(id))
        let relaunched = PlayerIdentityStore(defaults: defaults)
        var draft = JoinDraft(previous: relaunched.lastJoin(for: "demo42"))
        XCTAssertEqual(draft.mode, .saved)
        XCTAssertNil(draft.identity)
        XCTAssertNil(draft.selectedPlayer)
        draft.finishLoading([SavedPlayer(id: id, name: "Nova")])
        XCTAssertEqual(draft.selectedPlayer?.name, "Nova")
        XCTAssertEqual(draft.identity, .saved(id))
        draft.startLoading()
        XCTAssertNil(draft.identity)
        draft.finishLoading([SavedPlayer(id: id, name: "Orbit")])
        XCTAssertEqual(draft.selectedPlayer?.name, "Orbit")

        var other = JoinDraft(previous: relaunched.lastJoin(for: "NEXT42"))
        other.finishLoading(draft.players)
        XCTAssertEqual(other.mode, .guest)
        XCTAssertNil(other.identity)
    }

    func testRemovedPlayerCannotMatchByNameOrFallBackToGuest() {
        let id = UUID()
        var draft = JoinDraft()
        draft.guestName = "Nova"
        draft.mode = .saved
        draft.savedID = id
        draft.finishLoading([SavedPlayer(id: id, name: "Nova")])
        XCTAssertEqual(draft.identity, .saved(id))
        draft.finishLoading([SavedPlayer(id: UUID(), name: "Nova")])
        XCTAssertNil(draft.identity)
        draft.finishLoading([])
        XCTAssertNil(draft.identity)
        draft.finishLoading(nil)
        XCTAssertNil(draft.identity)
        draft.mode = .guest
        XCTAssertEqual(draft.identity, .guest("Nova"))
    }

    func testSwitchDuringLoadPreservesGuestEditsAndRequiresExplicitSavedChoice() {
        let id = UUID()
        let store = PlayerIdentityStore(defaults: defaults)
        store.saveJoin(code: "DEMO42", team: "Comets", identity: .saved(id))
        var draft = JoinDraft(previous: store.lastJoin(for: "DEMO42"))
        draft.mode = .guest
        draft.guestName = "  River "
        draft.finishLoading([SavedPlayer(id: id, name: "Nova")])
        XCTAssertEqual(draft.identity, .guest("River"))
        XCTAssertNil(draft.selectedPlayer)
        draft.mode = .saved
        XCTAssertEqual(draft.identity, .saved(id))
        draft.mode = .guest
        store.saveJoin(code: "DEMO42", team: "Comets", identity: .guest("River"))
        var next = JoinDraft(previous: store.lastJoin(for: "DEMO42"))
        next.finishLoading(draft.players)
        next.mode = .saved
        XCTAssertNil(next.identity)
        next.mode = .guest
        XCTAssertEqual(next.guestName, "River")
    }
}
