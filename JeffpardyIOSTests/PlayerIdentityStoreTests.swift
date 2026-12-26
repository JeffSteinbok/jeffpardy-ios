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

    func testGuestRelaunchWaitsForConfirmedRoomEvenWithEmptyRoster() {
        let room = UUID()
        let store = PlayerIdentityStore(defaults: defaults)
        store.saveJoin(roomID: room, team: "Comets", identity: .guest("River"))
        var draft = JoinDraft(previous: PlayerIdentityStore(defaults: defaults).lastJoin)
        XCTAssertNil(draft.identity)
        XCTAssertEqual(draft.team, "")
        draft.finishLoading(nil)
        XCTAssertNil(draft.identity)
        draft.finishLoading([], roomID: room)
        XCTAssertEqual(draft.identity, .guest("River"))
        XCTAssertEqual(draft.team, "Comets")
        draft.finishLoading([], roomID: UUID())
        XCTAssertNil(draft.identity)
        XCTAssertEqual(draft.team, "")
    }

    func testReusedCodeCannotRestoreGuestOrTeamWithoutSameRoom() {
        let store = PlayerIdentityStore(defaults: defaults)
        let room = UUID()
        store.saveJoin(roomID: room, team: "Comets", identity: .guest("River"))
        for scope in [UUID(), nil] {
            var draft = JoinDraft(previous: store.lastJoin)
            draft.finishLoading([], roomID: scope)
            XCTAssertEqual(draft.guestName, "")
            XCTAssertEqual(draft.team, "")
        }
        store.saveJoin(roomID: nil, team: "Comets", identity: .guest("River"))
        XCTAssertEqual(store.lastJoin?.identity, .guest(""))
        XCTAssertEqual(store.lastJoin?.team, "")
    }

    func testNewGameSameRoomRestoresSavedChoiceAcrossRelaunchWithNewSlot() {
        let id = UUID()
        let store = PlayerIdentityStore(defaults: defaults)
        for room in [UUID(), nil] {
            let oldSlot = store.playerID(for: "DEMO42", rosterID: id)
            store.saveJoin(roomID: room, team: "Comets", identity: .saved(id))
            let relaunched = PlayerIdentityStore(defaults: defaults)
            var draft = JoinDraft(previous: relaunched.lastJoin)
            XCTAssertNil(draft.identity)
            XCTAssertEqual(draft.team, "")
            draft.finishLoading([SavedPlayer(id: id, name: "Nova")], roomID: room)
            XCTAssertEqual(draft.identity, .saved(id))
            XCTAssertEqual(draft.team, room == nil ? "" : "Comets")
            XCTAssertNotEqual(relaunched.playerID(for: "NEXT42", rosterID: draft.selectedPlayer?.id), oldSlot)
            draft.startLoading()
            XCTAssertNil(draft.identity)
            draft.finishLoading([SavedPlayer(id: id, name: "Orbit")], roomID: room)
            XCTAssertEqual(draft.selectedPlayer?.name, "Orbit")
        }
    }

    func testDifferentRoomRejectsEvenSameSavedUUIDAndSameCode() {
        let id = UUID()
        let store = PlayerIdentityStore(defaults: defaults)
        store.saveJoin(roomID: UUID(), team: "Comets", identity: .saved(id))
        for room in [UUID(), nil] {
            var draft = JoinDraft(previous: store.lastJoin)
            draft.finishLoading([SavedPlayer(id: id, name: "Nova")], roomID: room)
            XCTAssertNil(draft.identity)
            XCTAssertNil(draft.savedID)
            XCTAssertEqual(draft.team, "")
        }
    }

    func testDeletedPlayerAfterRelaunchCannotRestoreByName() {
        let store = PlayerIdentityStore(defaults: defaults)
        for room in [UUID(), nil] {
            store.saveJoin(roomID: room, team: "Comets", identity: .saved(UUID()))
            var draft = JoinDraft(previous: store.lastJoin)
            draft.finishLoading([SavedPlayer(id: UUID(), name: "Nova")], roomID: room)
            XCTAssertNil(draft.identity)
            XCTAssertNil(draft.selectedPlayer)
            XCTAssertEqual(draft.team, "")
        }
    }

    func testReconnectedLobbyCannotCarrySavedSelectionIntoAnotherScope() {
        let player = SavedPlayer(id: UUID(), name: "Nova")
        for room in [UUID(), nil] {
            var draft = JoinDraft()
            draft.finishLoading([player], roomID: room)
            draft.mode = .saved
            draft.savedID = player.id
            draft.team = "Comets"
            draft.startLoading()
            draft.finishLoading([player], roomID: UUID())
            XCTAssertNil(draft.identity)
            XCTAssertEqual(draft.team, "")
        }
    }

    func testRosterRejectsAmbiguousOrInvalidIdentities() {
        let player = SavedPlayer(id: UUID(), name: "Nova")
        let empty = "00000000-0000-0000-0000-000000000000"
        XCTAssertNil(LobbyRoster(players: [player, player], roomHeader: nil))
        XCTAssertNil(LobbyRoster(players: [SavedPlayer(id: UUID(uuidString: empty)!, name: "Guest")], roomHeader: nil))
        XCTAssertNil(LobbyRoster(players: [], roomHeader: "invalid"))
        XCTAssertNil(LobbyRoster(players: [], roomHeader: empty))
        let room = UUID()
        XCTAssertEqual(LobbyRoster(players: [], roomHeader: room.uuidString)?.roomID, room)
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
        let room = UUID()
        let id = UUID()
        let store = PlayerIdentityStore(defaults: defaults)
        store.saveJoin(roomID: room, team: "Comets", identity: .saved(id))
        var draft = JoinDraft(previous: store.lastJoin)
        draft.mode = .guest
        draft.guestName = "  River "
        draft.finishLoading([SavedPlayer(id: id, name: "Nova")], roomID: room)
        XCTAssertEqual(draft.identity, .guest("River"))
        XCTAssertNil(draft.selectedPlayer)
        draft.mode = .saved
        XCTAssertEqual(draft.identity, .saved(id))
        draft.mode = .guest
        store.saveJoin(roomID: room, team: "Comets", identity: .guest("River"))
        var next = JoinDraft(previous: store.lastJoin)
        next.finishLoading(draft.players, roomID: room)
        next.mode = .saved
        XCTAssertNil(next.identity)
        next.mode = .guest
        XCTAssertEqual(next.guestName, "River")
    }
}
