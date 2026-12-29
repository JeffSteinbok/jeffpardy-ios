import XCTest
@testable import SignalRClient
@testable import JeffpardyIOS

final class SignalRModelDecodingTests: XCTestCase {
    func testTeamDictionaryDecodesServerPlayerPayload() throws {
        let data = Data(
            """
            {
              "Blue": {
                "name": "Blue",
                "players": [
                  {
                    "team": "Blue",
                    "name": "Jeff",
                    "connectionId": "connection-1",
                    "playerId": "player-1"
                  }
                ]
              }
            }
            """.utf8
        )

        let teams = try JSONDecoder().decode([String: Team].self, from: data)

        XCTAssertEqual(teams["Blue"]?.players.first?.name, "Jeff")
    }

    func testHostRoundDecodesServerPayloadWithAdditionalCategoryFields() throws {
        let data = Data(
            """
            {
              "id": 0,
              "categories": [
                {
                  "title": "SCIENCE",
                  "comment": "Experiments",
                  "airDate": "2026-08-20T00:00:00",
                  "clues": []
                }
              ]
            }
            """.utf8
        )

        let round = try JSONDecoder().decode(HostGameRound.self, from: data)

        XCTAssertEqual(round.name, "Jeffpardy")
        XCTAssertEqual(round.categories.first?.title, "SCIENCE")
        XCTAssertEqual(round.categories.first?.formattedAirDate, "8/20/2026")
    }

    func testCategoryPollIgnoresAnUnsupportedVersion() throws {
        let state = try JSONDecoder().decode(
            CategoryPollState.self,
            from: Data(#"{"version":2,"poll":{"differentShape":true}}"#.utf8)
        )

        XCTAssertEqual(state.version, 2)
        XCTAssertNil(state.poll)
    }

    func testCategoryPollDecodesNoVisiblePoll() throws {
        let state = try JSONDecoder().decode(
            CategoryPollState.self,
            from: Data(#"{"version":1,"poll":null}"#.utf8)
        )

        XCTAssertEqual(state.version, CategoryPollState.version)
        XCTAssertNil(state.poll)
    }

    func testCategoryBallotReceiptAndWinnersUseServerOptionOrder() throws {
        let result = try JSONDecoder().decode(
            CategoryBallotResult.self,
            from: Data(
                """
                {
                  "status": "alreadyVoted",
                  "state": {
                    "version": 1,
                    "poll": {
                      "id": "4a8fcafa-faf5-4ec5-85b0-966b590a3daf",
                      "status": "confirmed",
                      "remainingMilliseconds": 0,
                      "options": [{"id":"0","title":"Canadian Cities"},{"id":"1","title":"Astronomy"}],
                      "canVote": true,
                      "acceptedOptionId": "1",
                      "winnerIds": ["1", "0"],
                      "counts": null
                    }
                  }
                }
                """.utf8
            )
        )
        let poll = try XCTUnwrap(result.state.poll)

        XCTAssertFalse(poll.isBoardVote)
        XCTAssertEqual(poll.label(for: "1"), "Astronomy")
        XCTAssertEqual(result.status, "alreadyVoted")
        XCTAssertEqual(poll.status, .confirmed)
        XCTAssertEqual(poll.acceptedOptionId.flatMap(poll.title(for:)), "Astronomy")
        XCTAssertEqual(poll.winnerIds?.compactMap(poll.title(for:)), ["Astronomy", "Canadian Cities"])
        XCTAssertFalse(poll.canSubmit(at: .now, deadline: .now.advanced(by: .seconds(10))))
    }

    func testOpenCategoryPollStopsAcceptingVotesAtDeadline() throws {
        let poll = try JSONDecoder().decode(
            CategoryPoll.self,
            from: Data(
                """
                {
                  "id": "4a8fcafa-faf5-4ec5-85b0-966b590a3daf",
                  "status": "open",
                  "remainingMilliseconds": 12345,
                  "options": [{"id":"0","title":"Canadian Cities"}],
                  "canVote": true,
                  "acceptedOptionId": null,
                  "winnerIds": null
                }
                """.utf8
            )
        )
        let now = ContinuousClock.now
        let deadline = now.advanced(by: .milliseconds(poll.remainingMilliseconds))

        XCTAssertTrue(poll.canSubmit(at: now, deadline: deadline))
        XCTAssertFalse(poll.canSubmit(at: deadline, deadline: deadline))
    }

    func testFullBoardPollKeepsServerOrderAndSingleWinner() throws {
        let result = try JSONDecoder().decode(CategoryBallotResult.self, from: Data("""
        {
          "status":"alreadyVoted",
          "state":{"version":1,"poll":{
            "id":"4a8fcafa-faf5-4ec5-85b0-966b590a3daf","roundId":1,
            "status":"confirmed","remainingMilliseconds":0,"winnerSlots":1,
            "options":[
              {"id":"sky","title":"A • B • C • D • E • F","titles":["A","B","C","D","E","F"]},
              {"id":"sea","title":"G • H • I • J • K • L","titles":["G","H","I","J","K","L"]}
            ],
            "canVote":true,"acceptedOptionId":"sky","winnerIds":["sea"]
          }}
        }
        """.utf8))
        let poll = try XCTUnwrap(result.state.poll)
        XCTAssertTrue(poll.isBoardVote)
        XCTAssertEqual(poll.options.last?.titles, ["G", "H", "I", "J", "K", "L"])
        XCTAssertEqual(poll.acceptedOptionId.flatMap(poll.label(for:)), "Board 1")
        XCTAssertEqual(poll.winnerIds?.compactMap(poll.label(for:)), ["Board 2"])
        XCTAssertFalse(poll.canSubmit(at: .now, deadline: .now.advanced(by: .seconds(10))))
    }

    func testRoomRosterDecodesOpaqueIDAndUsesLobbyEndpoint() throws {
        let id = UUID()
        let players = try JSONDecoder().decode([SavedPlayer].self, from: Data(
            #"[{"id":"\#(id.uuidString.lowercased())","name":"Comet"}]"#.utf8
        ))
        XCTAssertEqual(players, [SavedPlayer(id: id, name: "Comet")])
        XCTAssertEqual(AppConfiguration.rosterURL(gameCode: "demo42").path, "/api/RoomHistory/Lobby/DEMO42/Roster")
    }

    func testHostClueDecodesServerPayload() throws {
        let data = Data(
            """
            {
              "clue": "This planet is known as the red planet.",
              "question": "What is Mars?"
            }
            """.utf8
        )

        let clue = try JSONDecoder().decode(HostClue.self, from: data)

        XCTAssertEqual(clue.question, "What is Mars?")
    }
}

@MainActor
final class HostRevealTests: XCTestCase {
    func testInlineFormattingAndEntitiesAreReadableWithoutWebRendering() {
        let content = HostClue(
            clue: "2 < 3 &amp; <i>café</i><br>R&D",
            question: "<a href='https://example.invalid'>A &#x26; <b>B</b></a> &mdash; &#233; 🐈"
        ).plainText
        XCTAssertEqual(content.clue, "2 < 3 & café\nR&D")
        XCTAssertEqual(content.question, "A & B — é 🐈")
    }

    func testHostTextIgnoresNonDisplayElementsAndDecodesOnce() {
        let content = HostClue(
            clue: "Read &lt;b&gt;literally&lt;/b&gt;",
            question: "<style>b{color:red}</style><b>Yes</b><script>hidden</script> &amp;lt;"
        ).plainText
        XCTAssertEqual(content.clue, "Read <b>literally</b>")
        XCTAssertEqual(content.question, "Yes &lt;")
    }

    func testPrivateRevealsIncludePlainTextBeforeActivationAndWithoutBuzzing() async {
        // Use the real SignalR parser without opening a socket. One WebSocket
        // frame may carry multiple record-separated invocations.

        let host = HostSecondaryViewModel()
        let connection = HubConnectionBuilder().withUrl(url: "https://example.invalid/hub").build()
        await host.registerHandlers(on: connection)
        await connection.processIncomingData(.string("{}\u{1e}"))

        func receive(_ events: String...) async {
            let frame = events.map { "{\"type\":1," + $0 + "}\u{1e}" }.joined()
            await connection.processIncomingData(.string(frame))
        }

        let round = HostGameRound(id: 0, categories: [])
        await receive(
            #""target":"startRound","arguments":[{"id":0,"categories":[]}]"#,
            #""target":"broadcastScores","arguments":[{"Blue":100}]"#,
            #""target":"showClue","arguments":[{"clue":"<b>Regular</b>","question":"One &amp; Two"}]"#
        )
        let regular = HostDisplayState.clue(HostClue(clue: "Regular", question: "One & Two"))
        XCTAssertEqual(host.displayState, regular)
        XCTAssertFalse(host.isDailyDouble)

        let player = #"{"name":"Sky","team":"Blue","connectionId":"p"}"#
        await receive(
            #""target":"activateBuzzer","arguments":[]"#,
            #""target":"assignWinner","arguments":[\#(player),120,[{"player":\#(player),"time":120}]]"#,
            #""target":"resetBuzzer","arguments":[]"#
        )
        XCTAssertEqual(host.topBuzzers.first?.time, 120)
        XCTAssertEqual(host.displayState, regular)
        await receive(#""target":"activateBuzzer","arguments":[]"#)
        XCTAssertTrue(host.topBuzzers.isEmpty)
        XCTAssertEqual(host.displayState, regular)

        await receive(#""target":"dailyDoublePhase","arguments":["Blue",false]"#)
        XCTAssertEqual(host.displayState, .round(round))
        await receive(
            #""target":"dailyDoublePhase","arguments":["Blue",true]"#,
            #""target":"showClue","arguments":[{"clue":"Double","question":"Two"}]"#
        )
        XCTAssertEqual(host.displayState, .clue(HostClue(clue: "Double", question: "Two")))

        XCTAssertTrue(host.isDailyDouble)
        await receive(
            #""target":"dailyDoublePhase","arguments":[null,false]"#,
            #""target":"clearClue","arguments":[]"#
        )
        XCTAssertEqual(host.displayState, .round(round))
        XCTAssertFalse(host.isDailyDouble)

        await receive(
            #""target":"startRound","arguments":[{"id":2,"categories":[]}]"#,
            #""target":"startFinalJeffpardy","arguments":[{"Blue":200}]"#,
            #""target":"showClue","arguments":[{"clue":"Final","question":"Three"}]"#,
            #""target":"showFinalJeffpardyClue","arguments":[]"#
        )
        XCTAssertTrue(host.isFinalRound)
        XCTAssertEqual(host.displayState, .clue(HostClue(clue: "Final", question: "Three")))
        await receive(#""target":"endGame","arguments":[{"Blue":400}]"#)
        XCTAssertEqual(host.displayState, .waiting)
        XCTAssertFalse(host.isFinalRound)
    }
}

@MainActor
final class PlayerSessionTests: XCTestCase {
    func testSameNameTeammatesUseOnlyTheVerifiedSlotOrLegacyID() {
        let first = Player(team: "Blue", name: "Sky", connectionId: "1", playerId: UUID().uuidString)
        let second = Player(team: "Blue", name: "Sky", connectionId: "2", playerId: UUID().uuidString)
        let unknown = Player(team: "Blue", name: "Sky", connectionId: "3", playerId: nil)
        let registration = PlayerRegistration()
        let legacy = first.playerId!
        XCTAssertNil(registration.verifiedID(legacyID: legacy))
        registration.roster = ["Blue": Team(name: "Blue", players: [first, second])]
        let original = registration.verifiedID(legacyID: legacy)
        XCTAssertTrue(first.matches(participantID: original))
        XCTAssertFalse(second.matches(participantID: original))
        XCTAssertFalse(unknown.matches(participantID: nil))

        registration.slot = second.playerId
        let confirmed = registration.verifiedID(legacyID: legacy)
        XCTAssertFalse(first.matches(participantID: confirmed))
        XCTAssertTrue(second.matches(participantID: confirmed))

        // An unrelated roster update cannot confirm a refused registration.
        registration.roster = ["Blue": Team(name: "Blue", players: [first])]
        XCTAssertNil(registration.verifiedID(legacyID: legacy))
        XCTAssertNil(PlayerRegistration().verifiedID(legacyID: legacy))
    }

    func testRemovalInvalidatesConnectionAndIgnoresLateEvents() async {
        let model = PlayerViewModel()
        let old = HubConnectionBuilder().withUrl(url: "https://example.invalid/hub").build()
        model.gameCode = "OLD123"
        await model.attach(old)
        await old.processIncomingData(.string("{}\u{1e}"))
        func receive(_ target: String) async {
            await old.processIncomingData(.string("{\"type\":1,\"target\":\"\(target)\",\"arguments\":[]}\u{1e}"))
        }
        await receive("activateBuzzer")
        XCTAssertEqual(model.buzzerState, .ready)
        await receive("playerRemoved")
        XCTAssertEqual(model.buzzerState, .inactive)
        XCTAssertEqual(model.connectionState, .disconnected)
        XCTAssertFalse(model.isJoined)
        XCTAssertFalse(model.hasSelectedGame)
        XCTAssertTrue(model.gameCode.isEmpty)
        XCTAssertTrue(model.errorMessage?.contains("removed") == true)
        await model.resumeConnection()
        XCTAssertEqual(model.connectionState, .disconnected)

        model.errorMessage = nil
        model.gameCode = "NEW123"
        await model.attach(HubConnectionBuilder().withUrl(url: "https://example.invalid/hub").build())
        await receive("activateBuzzer")
        await receive("showFinalJeffpardyClue")
        await receive("playerRemoved")
        XCTAssertEqual(model.gameCode, "NEW123")
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.buzzerState, .inactive)
        XCTAssertEqual(model.finalPhase, .inactive)
    }
}
