import XCTest
@testable import JeffpardyIOS

final class PlayerFeedTests: XCTestCase {
    private let decoder = JSONDecoder()

    func testLegacySnapshotAndSpentTiles() throws {
        let json = """
        {"view":{"revision":5000000000,"phase":"Board","round":0,
        "board":[{"title":"Examples","values":[100,null]}]},
        "active":false,"elapsed":0,"locked":false,"scores":{"Blue":-100},"future":true}
        """
        let sync = try decoder.decode(PlayerSnapshot.self, from: Data(json.utf8))
        XCTAssertNil(sync.media)
        XCTAssertEqual(sync.scores?["Blue"], -100)
        XCTAssertEqual(sync.view?.revision, 5_000_000_000)
        XCTAssertEqual(sync.view?.board?.first?.values, [100, nil])
    }

    func testPublicTextIsPhaseLimited() throws {
        for phase in ["DailyDouble", "FinalCategory", "FinalClue", "FinalTally", "Question", "Clue", "Unknown"] {
            let json = """
            {"revision":1,"phase":"\(phase)","round":1,"clue":"<b>One</b> &amp; two","answer":"Three"}
            """
            let view = try decoder.decode(PlayerProjection.self, from: Data(json.utf8))
            let showsClue = ["FinalClue", "FinalTally", "Question", "Clue"].contains(phase)
            XCTAssertEqual(view.publicClue, showsClue ? "One & two" : nil)
            XCTAssertEqual(view.publicAnswer, phase == "Question" ? "Three" : nil)
        }
    }

    func testIndependentRevisionsAndDeadline() throws {
        let now = ContinuousClock.now
        var feed = PlayerFeed(serverNow: 1000, now: now)
        let json = #"{"revision":9,"phase":"Clue","round":1,"remainingMs":4000}"#
        let clue = try decoder.decode(PlayerProjection.self, from: Data(json.utf8))
        feed.receive(clue, now: now)
        let sound = PlayerCue(revision: 1, cue: "dailyDouble", startedAt: 950, elapsedMs: 100, durationMs: 500)
        XCTAssertTrue(feed.accept(sound))
        XCTAssertFalse(feed.accept(sound))
        XCTAssertEqual(feed.offset(for: sound, now: now), 100)
        XCTAssertEqual(feed.offset(for: sound, now: now + .milliseconds(200)), 250)
        XCTAssertNil(feed.offset(for: sound, now: now + .milliseconds(450)))
        feed.receive(clue, now: now + .seconds(1))
        XCTAssertEqual(feed.deadline, now + .seconds(4))
        feed.stopClock()
        feed.receive(clue)
        XCTAssertNil(feed.deadline)
        XCTAssertTrue(feed.accept(PlayerCue(revision: 2, cue: nil, startedAt: 0, elapsedMs: 0, durationMs: 0)))
        XCTAssertFalse(feed.accept(sound))
        feed = PlayerFeed(serverNow: 1200)
        XCTAssertTrue(feed.accept(sound))
    }

    func testOnlyKnownSameOriginMedia() throws {
        let hub = try XCTUnwrap(URL(string: "https://example.org:8443/hub/game"))
        func asset(_ cue: String?) -> String? {
            PlayerCue(revision: 1, cue: cue, startedAt: 1, elapsedMs: 0, durationMs: 1)
                .asset(at: hub)?.absoluteString
        }
        XCTAssertEqual(asset("intro"), "https://example.org:8443/IntroVideo.mp4")
        for key in ["boardFill", "dailyDouble", "times-up", "finalJeffpardyReveal", "finalJeopardy"] {
            XCTAssertEqual(asset(key), "https://example.org:8443/sounds/\(key).mp3")
        }
        XCTAssertNil(asset(nil))
        XCTAssertNil(asset("https://other.example/video.mp4"))
        XCTAssertNil(asset("../intro"))
    }
}
