import Combine
import Foundation
import SignalRClient

@MainActor
final class PlayerViewModel: ObservableObject {
    @Published var gameCode = ""
    @Published var team = ""
    @Published var draft = JoinDraft()
    private var lobbySession = UUID()
    private var rosterRequest = UUID()
    private var userListVersion = 0

    var name: String { draft.selectedPlayer?.name ?? draft.guestName }
    private var selectedPlayer: SavedPlayer? { draft.selectedPlayer }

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
    @Published private(set) var isJoining = false

    private let hubURL: URL
    private let identityStore: PlayerIdentityStore
    private var connection: HubConnection?
    private var buzzerActivatedAt: ContinuousClock.Instant?
    private var earlyBuzzUnlockTask: Task<Void, Never>?
    private var finalClueShownAt: ContinuousClock.Instant?
    private var categoryPollUnavailable = false
    private var categoryPollSession = UUID()
    private var categoryRefreshTask: Task<Void, Never>?
    private var categoryRefreshRequested = false
    private var categoryDeadlineTask: Task<Void, Never>?

    init(
        hubURL: URL = AppConfiguration.hubURL,
        identityStore: PlayerIdentityStore = PlayerIdentityStore()
    ) {
        self.hubURL = hubURL
        self.identityStore = identityStore
    }

    private var playerID: String {
        identityStore.playerID(for: gameCode, rosterID: selectedPlayer?.id)
    }

    // An unregistered room or an older server may have no roster endpoint.
    // Manual joining stays available even if this optional lookup fails.
    func loadSavedPlayers() async {
        let code = gameCode
        guard code.count == 6, !isJoined else { return }
        let token = UUID()
        rosterRequest = token
        draft.startLoading()
        let request = URLRequest(
            url: AppConfiguration.rosterURL(gameCode: code),
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 6
        )
        let result = try? await URLSession.shared.data(for: request)
        guard rosterRequest == token, !Task.isCancelled, gameCode == code, !isJoined else { return }
        guard let (data, response) = result,
              (response as? HTTPURLResponse)?.statusCode == 200,
              let players = try? JSONDecoder().decode([SavedPlayer].self, from: data),
              Set(players.map(\.id)).count == players.count,
              players.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            draft.finishLoading(nil)
            return
        }
        draft.finishLoading(players)
    }

    var canJoin: Bool {
        gameCode.count == 6
            && !team.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && draft.identity != nil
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

        let lobby = UUID()
        lobbySession = lobby
        await resetConnection()
        guard lobbySession == lobby else { return }
        self.gameCode = normalizedCode
        let previous = identityStore.lastJoin(for: normalizedCode)
        draft = JoinDraft(previous: previous)
        team = previous?.team ?? ""
        connectionState = .connecting
        errorMessage = nil

        let newConnection = makeConnection()
        connection = newConnection
        await registerHandlers(on: newConnection)

        do {
            try await newConnection.start()
            guard connection === newConnection else { return }
            try await registerPlayerLobby(on: newConnection)
            guard connection === newConnection else { return }
            connectionState = .connected
        } catch {
            guard connection === newConnection else { return }
            connectionState = .disconnected
            errorMessage = "Unable to find that game: \(error.localizedDescription)"
            connection = nil
        }
    }

    func join() async {
        guard !isJoining, !isJoined else { return }
        guard canJoin, let identity = draft.identity else {
            errorMessage = "Enter a 6-character game code, team, and player name."
            return
        }

        guard let connection else { return }
        errorMessage = nil
        isJoining = true
        defer { isJoining = false }

        let version = userListVersion
        do {
            try await registerPlayer(on: connection)
            guard self.connection === connection else { return }
            // Unknown codes can complete a guest RPC without registering anyone.
            // The server broadcasts updateUsers before completing a successful join.
            guard version != userListVersion else {
                errorMessage = "Could not confirm your join. Check the game code and try again."
                return
            }
            team = team.trimmingCharacters(in: .whitespacesAndNewlines)
            if case .guest(let guestName) = identity { draft.guestName = guestName }
            identityStore.saveJoin(code: gameCode, team: team, identity: identity)
            isJoined = true
            requestCategoryPoll()
        } catch {
            guard self.connection === connection else { return }
            errorMessage = "Unable to join the game: \(error.localizedDescription)"
            if case .saved = identity { await loadSavedPlayers() }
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
        pauseCategoryPolling()
        let session = categoryPollSession
        await previousConnection?.stop()
        guard categoryPollSession == session else { return }
        errorMessage = nil
        let newConnection = makeConnection()
        connection = newConnection
        await registerHandlers(on: newConnection)

        do {
            try await newConnection.start()
            if wasJoined {
                try await registerPlayer(on: newConnection)
            } else {
                try await registerPlayerLobby(on: newConnection)
            }
            guard connection === newConnection else { return }
            connectionState = .connected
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
        guard isJoined else {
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
            try await connection?.send(
                method: "buzzIn",
                arguments: gameCode,
                reactionTime,
                handicap,
                playerID
            )
        } catch {
            buzzerState = .ready
            errorMessage = "The buzz could not be sent: \(error.localizedDescription)"
        }
    }

    func disconnect() async {
        lobbySession = UUID()
        await resetConnection()
    }

    private func resetConnection() async {
        earlyBuzzUnlockTask?.cancel()
        earlyBuzzUnlockTask = nil
        let previousConnection = connection
        connection = nil
        pauseCategoryPolling()
        categoryPoll = nil
        isJoined = false
        connectionState = .disconnected
        buzzerState = .inactive
        buzzerActivatedAt = nil
        rosterRequest = UUID()
        draft = JoinDraft()
        team = ""
        teams = [:]
        scores = [:]
        isGameOver = false
        finalPhase = .inactive
        finalMaxWager = 0
        finalWagerText = ""
        finalWager = nil
        finalResponse = ""
        isFinalResponseSubmitted = false
        finalClueShownAt = nil
        await previousConnection?.stop()
    }

    private func registerHandlers(on connection: HubConnection) async {
        await connection.on("updateUsers") { [weak self, weak connection] (teams: [String: Team]) in
            await MainActor.run {
                guard let self, let connection, self.connection === connection else { return }
                self.userListVersion += 1
                self.teams = teams
            }
        }

        await connection.on("broadcastScores") { [weak self] (scores: [String: Int]) in
            await MainActor.run {
                self?.scores = scores
            }
        }

        await connection.on("endGame") { [weak self] (scores: [String: Int]) in
            await MainActor.run {
                self?.scores = scores
                self?.isGameOver = true
                self?.finalPhase = .inactive
            }
        }

        await connection.on("activateBuzzer") { [weak self] in
            await MainActor.run {
                self?.buzzerActivatedAt = .now
                self?.buzzerState = .ready
            }
        }

        await connection.on("resetBuzzer") { [weak self] in
            await MainActor.run {
                self?.buzzerActivatedAt = nil
                self?.buzzerState = .inactive
            }
        }

        await connection.on("assignWinner") {
            [weak self] (player: Player, reactionTime: Int, _: [BuzzerAttempt]) in
            await MainActor.run {
                guard let self else {
                    return
                }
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

        await connection.on("startFinalJeffpardy") { [weak self] (scores: [String: Int]) in
            await MainActor.run {
                guard let self, !self.team.isEmpty else {
                    return
                }

                let isNewFinal = self.finalPhase == .inactive
                self.scores = scores
                self.finalMaxWager = max(scores[self.team] ?? 0, 0)
                self.finalPhase = .wager
                if isNewFinal {
                    self.finalWager = nil
                    self.finalWagerText = self.finalMaxWager == 0 ? "0" : ""
                    self.finalResponse = ""
                    self.isFinalResponseSubmitted = false
                    self.finalClueShownAt = nil
                }

                if self.finalMaxWager == 0 && self.finalWager == nil {
                    Task {
                        await self.submitFinalWager()
                    }
                }
            }
        }

        await connection.on("showFinalJeffpardyClue") { [weak self] in
            await MainActor.run {
                self?.finalClueShownAt = .now
                self?.finalPhase = .response
            }
        }

        await connection.on("endFinalJeffpardy") { [weak self] in
            await MainActor.run {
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
                self.pauseCategoryPolling()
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
                self.pauseCategoryPolling()
                if let error {
                    self.errorMessage = "Connection closed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func pauseCategoryPolling() {
        categoryPollSession = UUID()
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
        let session = categoryPollSession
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
            if !Task.isCancelled, self?.categoryPollSession == session {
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
        let session = categoryPollSession
        defer {
            if categoryPollSession == session {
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
            guard categoryPollSession == session else { return }
            applyCategoryPoll(result.state)
            if categoryPoll?.id == pollID {
                switch result.status {
                case "accepted", "alreadyVoted", "closed", "stalePoll":
                    break
                case "notEligible":
                    categoryBallotMessage = "Rejoin the game to vote."
                case "invalidOption":
                    categoryBallotMessage = "Choose an option from the current ballot."
                default:
                    categoryBallotMessage = "The server could not accept your vote."
                }
            }
        } catch {
            guard categoryPollSession == session else { return }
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
        guard finalPhase == .wager, finalWager == nil else {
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
            try await connection?.send(
                method: "submitWager",
                arguments: gameCode,
                wager,
                playerID
            )
            finalWager = wager
        } catch {
            errorMessage = "The wager could not be submitted: \(error.localizedDescription)"
        }
    }

    func submitFinalResponse() async {
        guard finalPhase == .response, !isFinalResponseSubmitted else {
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
            try await connection?.send(
                method: "submitAnswer",
                arguments: gameCode,
                trimmedResponse,
                responseTime,
                playerID
            )
            isFinalResponseSubmitted = true
        } catch {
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
        let playerID = self.playerID
        let rosterID = selectedPlayer?.id.uuidString
        let _: Void = try await Self.withHubTimeout {
            if let rosterID {
                try await connection.invoke(method: "connectRosterPlayer", arguments: code, team, rosterID, playerID)
            } else {
                try await connection.invoke(method: "connectPlayer", arguments: code, team, name, playerID)
            }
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
