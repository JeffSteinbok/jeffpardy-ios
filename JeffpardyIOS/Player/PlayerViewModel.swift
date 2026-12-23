import Combine
import Foundation
import SignalRClient

@MainActor
final class PlayerViewModel: ObservableObject {
    @Published var gameCode = ""
    @Published var team = ""
    @Published var name = ""
    @Published private(set) var connectionState = PlayerConnectionState.disconnected
    @Published private(set) var buzzerState = BuzzerState.inactive
    @Published private(set) var isJoined = false
    @Published private(set) var teams: [String: Team] = [:]
    @Published private(set) var scores: [String: Int] = [:]
    @Published private(set) var isGameOver = false
    @Published var handicap = 0
    @Published private(set) var finalPhase = FinalJeffpardyPhase.inactive
    @Published private(set) var finalMaxWager = 0
    @Published var finalWagerText = ""
    @Published private(set) var finalWager: Int?
    @Published var finalResponse = ""
    @Published private(set) var isFinalResponseSubmitted = false
    @Published private(set) var winnerFeedbackToken = 0
    @Published var errorMessage: String?
    @Published private(set) var categoryPoll: CategoryPoll?
    @Published private(set) var categoryPollDeadline = ContinuousClock.now
    @Published private(set) var isSubmittingCategoryBallot = false
    @Published private(set) var isRecoveringCategoryBallot = false
    @Published private(set) var categoryBallotMessage: String?
    @Published private var isJoining = false

    @Published private(set) var feed: PlayerFeed?
    @Published private(set) var wagerRecorded = false
    let playback = PlayerPlayback()
    private var awaitingSnapshot = false
    private var teamLocked = false

    private let hubURL: URL
    private let identityStore: PlayerIdentityStore
    private var connection: HubConnection?
    private var buzzerActivatedAt: ContinuousClock.Instant?
    private var earlyBuzzUnlockTask: Task<Void, Never>?
    private var finalClueShownAt: ContinuousClock.Instant?
    private var categoryPollUnavailable = false
    private var registrationID = UUID()
    private var categoryRefreshTask: Task<Void, Never>?
    private var categoryRefreshRequested = false
    private var categoryDeadlineTask: Task<Void, Never>?

    init(
        hubURL: URL = AppConfiguration.hubURL,
        identityStore: PlayerIdentityStore = PlayerIdentityStore()
    ) {
        self.hubURL = hubURL
        self.identityStore = identityStore
        name = identityStore.lastPlayerName
        team = identityStore.lastTeamName
    }

    var canJoin: Bool {
        gameCode.count == 6
            && !team.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && connectionState == .connected
            && !isJoining
    }

    var sortedTeams: [Team] {
        teams.values.sorted {
            let leftScore = scores[$0.name] ?? 0
            let rightScore = scores[$1.name] ?? 0
            if leftScore != rightScore {
                return leftScore > rightScore
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func connectToLobby(gameCode: String) async {
        let normalizedCode = gameCode.uppercased()
        guard normalizedCode.count == 6 else {
            errorMessage = "Enter a 6-character game code."
            return
        }

        await disconnect()
        self.gameCode = normalizedCode
        connectionState = .connecting
        errorMessage = nil

        let newConnection = makeConnection()
        connection = newConnection
        await registerHandlers(on: newConnection)

        do {
            try await newConnection.start()
            guard connection === newConnection else { return }
            connectionState = .connected
            try await registerPlayerLobby(on: newConnection)
        } catch {
            guard connection === newConnection else { return }
            connectionState = .disconnected
            errorMessage = "Unable to find that game: \(error.localizedDescription)"
            connection = nil
        }
    }

    func join() async {
        guard !isJoining else { return }
        guard canJoin else {
            errorMessage = "Enter a 6-character game code, team, and player name."
            return
        }

        guard let connection else { return }
        errorMessage = nil
        isJoining = true
        defer { isJoining = false }

        do {
            try await registerPlayer(on: connection)
            guard self.connection === connection else { return }
            identityStore.savePlayer(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                team: team.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            isJoined = true
            followGame(on: connection)
            requestCategoryPoll()
        } catch {
            guard self.connection === connection else { return }
            errorMessage = "Unable to join the game: \(error.localizedDescription)"
        }
    }

    func resumeConnection() async {
        guard !gameCode.isEmpty else {
            return
        }

        let wasJoined = isJoined
        let previousConnection = connection
        connection = nil
        connectionState = .reconnecting
        pauseSession()
        let session = registrationID
        await previousConnection?.stop()
        guard registrationID == session else { return }
        errorMessage = nil
        let newConnection = makeConnection()
        connection = newConnection
        await registerHandlers(on: newConnection)

        do {
            try await newConnection.start()
            guard connection === newConnection else { return }
            if wasJoined {
                try await registerPlayer(on: newConnection)
            } else {
                try await registerPlayerLobby(on: newConnection)
            }
            guard connection === newConnection else { return }
            connectionState = .connected
            if wasJoined { followGame(on: newConnection) }
            requestCategoryPoll()
        } catch {
            guard connection === newConnection else { return }
            connectionState = .disconnected
            errorMessage = wasJoined
                ? "Unable to reconnect to the game: \(error.localizedDescription)"
                : "Unable to reconnect to the lobby: \(error.localizedDescription)"
        }
    }

    func buzz() async {
        guard isJoined, connectionState == .connected, let connection else {
            return
        }

        guard case .ready = buzzerState, let buzzerActivatedAt else {
            applyEarlyBuzzLockout()
            return
        }

        let duration = buzzerActivatedAt.duration(to: .now)
        let reactionTime = max(0, Int(duration.components.seconds * 1_000)
            + Int(duration.components.attoseconds / 1_000_000_000_000_000))
        buzzerState = .submitted(reactionTime: reactionTime)

        do {
            try await connection.send(
                method: "buzzIn",
                arguments: gameCode,
                reactionTime,
                handicap,
                identityStore.playerID(for: gameCode)
            )
        } catch {
            guard self.connection === connection, self.buzzerActivatedAt == buzzerActivatedAt else { return }
            buzzerState = .ready
            errorMessage = "The buzz could not be sent: \(error.localizedDescription)"
        }
    }

    func disconnect() async {
        earlyBuzzUnlockTask?.cancel()
        earlyBuzzUnlockTask = nil
        let previousConnection = connection
        connection = nil
        pauseSession()
        categoryPoll = nil
        isJoined = false
        connectionState = .disconnected
        buzzerState = .inactive
        buzzerActivatedAt = nil
        teams = [:]
        scores = [:]
        isGameOver = false
        finalPhase = .inactive
        finalMaxWager = 0
        wagerRecorded = false
        finalWagerText = ""
        finalWager = nil
        finalResponse = ""
        isFinalResponseSubmitted = false
        finalClueShownAt = nil
        await previousConnection?.stop()
    }

    private func registerHandlers(on connection: HubConnection) async {
        await connection.on("playerSync") { [weak self, weak connection] (snapshot: PlayerSnapshot) in
            await MainActor.run {
                guard let self, let connection, self.connection === connection,
                      self.awaitingSnapshot else { return }
                self.awaitingSnapshot = false
                self.restore(snapshot)
            }
        }

        await connection.on("playerView") { [weak self, weak connection] (view: PlayerProjection) in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.feed?.receive(view)
            }
        }

        await connection.on("playerMedia") { [weak self, weak connection] (event: PlayerCue) in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.receive(event)
            }
        }

        await connection.on("updateUsers") { [weak self, weak connection] (teams: [String: Team]) in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.teams = teams
            }
        }

        await connection.on("broadcastScores") { [weak self, weak connection] (scores: [String: Int]) in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.scores = scores
            }
        }

        await connection.on("endGame") { [weak self, weak connection] (scores: [String: Int]) in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.scores = scores
                self?.isGameOver = true
                self?.finalPhase = .inactive
            }
        }

        await connection.on("activateBuzzer") { [weak self, weak connection] in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                if self?.feed != nil && self?.teamLocked == true {
                    self?.buzzerState = .locked
                    return
                }
                self?.buzzerActivatedAt = .now
                self?.buzzerState = .ready
            }
        }

        await connection.on("resetBuzzer") { [weak self, weak connection] in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.teamLocked = false
                self?.buzzerActivatedAt = nil
                self?.buzzerState = .inactive
            }
        }

        await connection.on("assignWinner") {
            [weak self, weak connection] (player: Player, reactionTime: Int, _: [BuzzerAttempt]) in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                guard let self else {
                    return
                }
                self.feed?.stopClock()
                if player.team == self.team { self.teamLocked = true }
                self.buzzerState = .winner(
                    name: player.name,
                    team: player.team,
                    reactionTime: reactionTime
                )
                if player.name == self.name && player.team == self.team {
                    self.winnerFeedbackToken += 1
                }
            }
        }

        await connection.on("startFinalJeffpardy") { [weak self, weak connection] (scores: [String: Int]) in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                guard let self, !self.team.isEmpty else {
                    return
                }

                let isNewFinal = self.finalPhase == .inactive
                self.scores = scores
                self.finalMaxWager = max(scores[self.team] ?? 0, 0)
                self.finalPhase = .wager
                if isNewFinal {
                    self.wagerRecorded = false
                    self.finalWager = nil
                    self.finalWagerText = self.finalMaxWager == 0 ? "0" : ""
                    self.finalResponse = ""
                    self.isFinalResponseSubmitted = false
                    self.finalClueShownAt = nil
                }

                if self.connectionState == .connected && self.finalMaxWager == 0 && !self.wagerRecorded {
                    Task {
                        await self.submitFinalWager()
                    }
                }
            }
        }

        await connection.on("showFinalJeffpardyClue") { [weak self, weak connection] in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.finalClueShownAt = .now
                self?.finalPhase = .response
            }
        }

        await connection.on("endFinalJeffpardy") { [weak self, weak connection] in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.feed?.stopClock()
                self?.finalPhase = .ended
            }
        }

        await connection.on("categoryPollChanged") { [weak self, weak connection] in
            await MainActor.run {
                guard let connection, self?.connection === connection else { return }
                self?.requestCategoryPoll()
            }
        }

        await connection.onReconnecting { [weak self, weak connection] _ in
            await MainActor.run {
                guard let self, let connection, self.connection === connection else { return }
                self.connectionState = .reconnecting
                self.pauseSession()
            }
        }

        await connection.onReconnected { [weak self, weak connection] in
            Task { @MainActor in
                guard let self, let connection, self.connection === connection else { return }
                do {
                    if self.isJoined {
                        try await self.registerPlayer(on: connection)
                    } else {
                        try await self.registerPlayerLobby(on: connection)
                    }
                    guard self.connection === connection else { return }
                    self.connectionState = .connected
                    if self.isJoined { self.followGame(on: connection) }
                    self.requestCategoryPoll()
                } catch {
                    guard self.connection === connection else { return }
                    self.connectionState = .disconnected
                    self.errorMessage = "Reconnected, but could not rejoin the game."
                }
            }
        }

        await connection.onClosed { [weak self, weak connection] error in
            await MainActor.run {
                guard let self, let connection, self.connection === connection else { return }
                self.connectionState = .disconnected
                self.pauseSession()
                if let error {
                    self.errorMessage = "Connection closed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func followGame(on connection: HubConnection) {
        let code = gameCode
        let session = registrationID
        awaitingSnapshot = true
        Task { [weak self] in
            guard self?.registrationID == session else { return }
            // Optional capability. Never block joining, voting or the buzzer on this call.
            let _: Void? = try? await Self.withHubTimeout {
                try await connection.invoke(method: "FollowGame", arguments: code)
            }
            guard let self, self.registrationID == session else { return }
            self.awaitingSnapshot = false
            // A phase replay may have arrived while timed input was disconnected.
            if self.finalPhase == .wager && self.finalMaxWager == 0 && !self.wagerRecorded {
                await self.submitFinalWager()
            }
        }
    }

    private func receive(_ event: PlayerCue) {
        guard feed?.accept(event) == true, let feed else { return }
        playback.replace(with: event, from: hubURL, feed: feed)
    }

    private func restore(_ snapshot: PlayerSnapshot) {
        let now = ContinuousClock.now
        feed = PlayerFeed(serverNow: snapshot.serverNow, now: now)
        if let view = snapshot.view { feed?.receive(view, now: now) }
        if let scores = snapshot.scores { self.scores = scores }
        teamLocked = snapshot.locked
        earlyBuzzUnlockTask?.cancel()
        buzzerActivatedAt = nil
        if let winner = snapshot.winner {
            feed?.stopClock()
            buzzerState = .winner(name: winner.name, team: winner.team, reactionTime: snapshot.winningTime ?? 0)
        } else if teamLocked {
            buzzerState = .locked
        } else if snapshot.active {
            buzzerActivatedAt = now - .milliseconds(max(0, snapshot.elapsed))
            buzzerState = .ready
        } else {
            buzzerState = .inactive
        }
        if finalPhase != .inactive {
            if let recorded = snapshot.wagered {
                wagerRecorded = recorded
                if !recorded { finalWager = nil }
            }
            if let answered = snapshot.answered { isFinalResponseSubmitted = answered }
            if finalPhase == .response, let elapsed = snapshot.finalElapsed {
                finalClueShownAt = now - .milliseconds(max(0, elapsed))
            }
        }
        if let media = snapshot.media { receive(media) }
    }

    func suspendGame() {
        awaitingSnapshot = false
        feed = nil
        playback.stop()
        teamLocked = false
        earlyBuzzUnlockTask?.cancel()
        buzzerActivatedAt = nil
        buzzerState = .inactive
        finalClueShownAt = nil
    }

    private func pauseSession() {
        suspendGame()
        registrationID = UUID()
        categoryRefreshTask?.cancel()
        categoryRefreshTask = nil
        categoryDeadlineTask?.cancel()
        categoryDeadlineTask = nil
        categoryRefreshRequested = false
        categoryPollUnavailable = false
        isSubmittingCategoryBallot = false
        isRecoveringCategoryBallot = false
        categoryBallotMessage = nil
    }

    private func requestCategoryPoll() {
        guard isJoined, connectionState == .connected, !categoryPollUnavailable,
              let connection else { return }

        categoryRefreshRequested = true
        guard categoryRefreshTask == nil, !isSubmittingCategoryBallot else { return }

        let code = gameCode
        let session = registrationID
        categoryRefreshTask = Task { [weak self] in
            while let self, self.categoryRefreshRequested, !Task.isCancelled {
                self.categoryRefreshRequested = false
                do {
                    let state: CategoryPollState = try await Self.withHubTimeout {
                        try await connection.invoke(
                            method: "GetCategoryPoll", arguments: code, CategoryPollState.version
                        )
                    }
                    guard !Task.isCancelled else { return }
                    let previousPollID = self.categoryPoll?.id
                    self.applyCategoryPoll(state)
                    if self.isRecoveringCategoryBallot {
                        self.isRecoveringCategoryBallot = false
                        if let poll = self.categoryPoll, poll.id == previousPollID,
                           poll.canSubmit(at: .now, deadline: self.categoryPollDeadline) {
                            self.categoryBallotMessage = "No vote was recorded. You can try again."
                        } else {
                            self.categoryBallotMessage = nil
                        }
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    if case SignalRError.invocationError(let message) = error,
                       message.localizedCaseInsensitiveContains("Unknown hub method")
                        || message.localizedCaseInsensitiveContains("Method does not exist") {
                        self.categoryPollUnavailable = true
                        self.categoryPoll = nil
                        self.isRecoveringCategoryBallot = false
                        break
                    }

                    // An invalidation or deadline read can fail even while the transport is connected.
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    self.categoryRefreshRequested = true
                }
                if self.categoryPollUnavailable { break }
            }
            if !Task.isCancelled, self?.registrationID == session {
                self?.categoryRefreshTask = nil
            }
        }
    }

    private func applyCategoryPoll(_ state: CategoryPollState) {
        categoryPollUnavailable = state.version != CategoryPollState.version
        if categoryPoll?.id != state.poll?.id || state.poll?.acceptedOptionId != nil {
            categoryBallotMessage = nil
        }
        categoryPoll = state.poll
        categoryDeadlineTask?.cancel()
        categoryDeadlineTask = nil

        guard let poll = categoryPoll, poll.status == .open else { return }
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(max(0, poll.remainingMilliseconds)))
        categoryPollDeadline = deadline
        categoryDeadlineTask = Task { [weak self] in
            try? await ContinuousClock().sleep(until: deadline)
            guard !Task.isCancelled else { return }
            self?.requestCategoryPoll()
        }
    }

    func submitCategoryBallot(pollID: UUID, optionID: String) async {
        guard isJoined, connectionState == .connected,
              !isSubmittingCategoryBallot, !isRecoveringCategoryBallot,
              let connection, let poll = categoryPoll, poll.id == pollID,
              poll.canSubmit(at: .now, deadline: categoryPollDeadline),
              poll.options.contains(where: { $0.id == optionID }) else { return }

        // A read begun before the vote cannot overwrite the resulting receipt.
        categoryRefreshTask?.cancel()
        categoryRefreshTask = nil
        isSubmittingCategoryBallot = true
        categoryBallotMessage = nil
        let code = gameCode
        let session = registrationID
        defer {
            if registrationID == session {
                isSubmittingCategoryBallot = false
                requestCategoryPoll()
            }
        }

        do {
            let result: CategoryBallotResult = try await Self.withHubTimeout {
                try await connection.invoke(
                    method: "CastCategoryBallot",
                    arguments: code, CategoryPollState.version, pollID.uuidString, optionID
                )
            }
            guard registrationID == session else { return }
            applyCategoryPoll(result.state)
            if categoryPoll?.id == pollID {
                switch result.status {
                case "accepted", "alreadyVoted", "closed", "stalePoll":
                    break
                case "notEligible":
                    categoryBallotMessage = "Rejoin the game to vote."
                case "invalidOption":
                    categoryBallotMessage = "Choose a category from the current ballot."
                default:
                    categoryBallotMessage = "The server could not accept your vote."
                }
            }
        } catch {
            guard registrationID == session else { return }
            isRecoveringCategoryBallot = true
            categoryBallotMessage = "Could not verify your vote. Checking with the server."
        }
    }

    private struct HubInvocationTimeout: LocalizedError {
        var errorDescription: String? { "The server took too long to respond." }
    }

    private static func withHubTimeout<Value>(
        _ invoke: @escaping () async throws -> Value
    ) async throws -> Value {
        // SignalR 1.0 does not cancel an invocation that is awaiting its completion message.
        let (results, continuation) = AsyncThrowingStream<Value, Error>.makeStream()
        let invocation = Task {
            do {
                try Task.checkCancellation()
                continuation.yield(try await invoke())
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(8))
            continuation.finish(throwing: HubInvocationTimeout())
        }
        defer {
            invocation.cancel()
            timeout.cancel()
        }

        for try await result in results {
            return result
        }
        throw CancellationError()
    }

    func submitFinalWager() async {
        guard connectionState == .connected, let connection, finalPhase == .wager, !wagerRecorded else {
            return
        }
        guard
            let wager = Int(finalWagerText),
            (0...finalMaxWager).contains(wager)
        else {
            errorMessage = "Enter a wager between 0 and \(finalMaxWager)."
            return
        }

        do {
            try await connection.send(
                method: "submitWager",
                arguments: gameCode,
                wager,
                identityStore.playerID(for: gameCode)
            )
            guard self.connection === connection else { return }
            wagerRecorded = true
            finalWager = wager
        } catch {
            guard self.connection === connection else { return }
            errorMessage = "The wager could not be submitted: \(error.localizedDescription)"
        }
    }

    func submitFinalResponse() async {
        guard connectionState == .connected, let connection, finalPhase == .response, !isFinalResponseSubmitted else {
            return
        }
        guard let finalClueShownAt else {
            errorMessage = "Wait for the Final Jeffpardy clue before responding."
            return
        }

        let trimmedResponse = finalResponse.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedResponse.isEmpty else {
            errorMessage = "Enter your Final Jeffpardy response."
            return
        }

        let duration = finalClueShownAt.duration(to: .now)
        let responseTime = max(0, Int(duration.components.seconds * 1_000)
            + Int(duration.components.attoseconds / 1_000_000_000_000_000))

        do {
            try await connection.send(
                method: "submitAnswer",
                arguments: gameCode,
                trimmedResponse,
                responseTime,
                identityStore.playerID(for: gameCode)
            )
            guard self.connection === connection else { return }
            isFinalResponseSubmitted = true
        } catch {
            guard self.connection === connection else { return }
            errorMessage = "The response could not be submitted: \(error.localizedDescription)"
        }
    }

    private func makeConnection() -> HubConnection {
        HubConnectionBuilder()
            .withUrl(url: hubURL.absoluteString)
            .withAutomaticReconnect()
            .build()
    }

    private func registerPlayerLobby(on connection: HubConnection) async throws {
        try await connection.send(
            method: "connectPlayerLobby",
            arguments: gameCode.uppercased()
        )
    }

    private func registerPlayer(on connection: HubConnection) async throws {
        let code = gameCode.uppercased()
        let team = team.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let playerID = identityStore.playerID(for: gameCode)
        let _: Void = try await Self.withHubTimeout {
            try await connection.invoke(method: "connectPlayer", arguments: code, team, name, playerID)
        }
    }

    private func applyEarlyBuzzLockout() {
        guard buzzerState == .inactive else {
            return
        }

        buzzerState = .locked
        earlyBuzzUnlockTask?.cancel()
        earlyBuzzUnlockTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else {
                return
            }
            self?.buzzerState = .inactive
        }
    }
}
