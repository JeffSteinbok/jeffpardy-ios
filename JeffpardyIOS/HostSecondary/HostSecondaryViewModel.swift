import Foundation
import SignalRClient

@MainActor
final class HostSecondaryViewModel: ObservableObject {
    @Published private(set) var connectionState = PlayerConnectionState.disconnected
    @Published private(set) var displayState = HostDisplayState.waiting
    @Published private(set) var isFinalRound = false
    @Published private(set) var isDailyDouble = false
    @Published private(set) var topBuzzers: [BuzzerAttempt] = []
    @Published private(set) var teams: [String: Team] = [:]
    @Published var errorMessage: String?

    private let hubURL: URL
    private var nextClueIsDailyDouble = false
    private var currentRound: HostGameRound?
    private var connection: HubConnection?
    private var gameCode = ""
    private var hostCode = ""

    init(hubURL: URL = AppConfiguration.hubURL) {
        self.hubURL = hubURL
    }

    var isConnected: Bool {
        connectionState == .connected
    }

    func connect(gameCode: String, hostCode: String) async {
        await disconnect()
        self.gameCode = gameCode.uppercased()
        self.hostCode = hostCode.uppercased()
        connectionState = .connecting
        errorMessage = nil

        let newConnection = HubConnectionBuilder()
            .withUrl(url: hubURL.absoluteString)
            .withAutomaticReconnect()
            .build()
        connection = newConnection
        await registerHandlers(on: newConnection)

        do {
            try await newConnection.start()
            try await registerHost(on: newConnection)
            connectionState = .connected
        } catch {
            connectionState = .disconnected
            errorMessage = "Unable to connect the host display: \(error.localizedDescription)"
            connection = nil
        }
    }

    func disconnect() async {
        if let connection {
            await connection.stop()
        }
        connection = nil
        connectionState = .disconnected
        resetDisplay()
        teams = [:]
    }

    private func clearClue() {
        displayState = currentRound.map(HostDisplayState.round) ?? .waiting
        nextClueIsDailyDouble = false
        isDailyDouble = false
        topBuzzers = []
    }

    private func resetDisplay() {
        currentRound = nil
        isFinalRound = false
        clearClue()
    }

    func registerHandlers(on connection: HubConnection) async {
        await connection.on("updateUsers") { [weak self] (teams: [String: Team]) in
            await MainActor.run {
                self?.teams = teams
            }
        }

        await connection.on("startRound") { [weak self] (round: HostGameRound) in
            await MainActor.run {
                self?.isFinalRound = round.id == 2
                self?.currentRound = round
                self?.clearClue()
            }
        }

        // SignalR Swift decodes a whole frame before dispatching any event. An
        // unregistered event with arguments drops even a showClue in the same frame.
        await connection.on("broadcastScores") { (_: [String: Int]) in }
        await connection.on("submitWager") { (_: Player, _: Int) in }
        await connection.on("wagerLockedIn") { (_: String) in }
        await connection.on("submitAnswer") { (_: Player, _: String, _: Int) in }

        await connection.on("dailyDoublePhase") { [weak self] (team: String?, answering: Bool) in
            await MainActor.run {
                // A null team ends judging. Keep the clue until the board returns.
                guard team != nil else { return }
                self?.clearClue()
                self?.nextClueIsDailyDouble = answering
            }
        }

        await connection.on("clearClue") { [weak self] in
            await MainActor.run { self?.clearClue() }
        }

        await connection.on("startFinalJeffpardy") { [weak self] (_: [String: Int]) in
            await MainActor.run {
                self?.clearClue()
                self?.isFinalRound = true
            }
        }

        await connection.on("endGame") { [weak self] (_: [String: Int]) in
            await MainActor.run { self?.resetDisplay() }
        }

        await connection.on("showClue") { [weak self] (clue: HostClue) in
            await MainActor.run {
                guard let self else { return }
                let content = clue.plainText
                // Older boards never send clearClue. Consume the phase once.
                self.isDailyDouble = self.nextClueIsDailyDouble
                self.nextClueIsDailyDouble = false
                self.topBuzzers = []
                self.displayState = .clue(content)
            }
        }

        // Re-arming the buzzer starts a new race, so the winner on screen is stale the
        // moment the host activates it again. `resetBuzzer` deliberately does not clear:
        // the host is still judging the buzz that just resolved.
        await connection.on("activateBuzzer") { [weak self] in
            await MainActor.run {
                self?.topBuzzers = []
            }
        }

        await connection.on("assignWinner") {
            [weak self] (_: Player, _: Int, topBuzzers: [BuzzerAttempt]) in
            await MainActor.run {
                self?.topBuzzers = topBuzzers
            }
        }

        await connection.onReconnecting { [weak self] _ in
            await MainActor.run {
                self?.clearClue()
                self?.connectionState = .reconnecting
            }
        }

        await connection.onReconnected { [weak self] in
            guard let self else {
                return
            }

            do {
                try await self.registerHost(on: connection)
                await MainActor.run {
                    self.connectionState = .connected
                }
            } catch {
                await MainActor.run {
                    self.connectionState = .disconnected
                    self.errorMessage = "Reconnected, but could not restore the host display."
                }
            }
        }

        await connection.onClosed { [weak self] error in
            await MainActor.run {
                self?.resetDisplay()
                self?.connectionState = .disconnected
                if let error {
                    self?.errorMessage = "Host connection closed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func registerHost(on connection: HubConnection) async throws {
        try await connection.send(
            method: "connectHost",
            arguments: gameCode,
            hostCode
        )
    }
}

