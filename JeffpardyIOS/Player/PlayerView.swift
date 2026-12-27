import SwiftUI
import UIKit
import AudioToolbox

struct PlayerLobbyActiveKey: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

struct PlayerView: View {
    @Binding var pendingGameCode: String?
    let onExit: () -> Void
    @StateObject private var viewModel = PlayerViewModel()
    @StateObject private var nearbyBrowser = NearbyGameBrowser()
    @Environment(\.dynamicTypeSize) private var tabletType
    @Environment(\.scenePhase) private var scenePhase
    private var hasSelectedGame: Bool { viewModel.hasSelectedGame }
    @State private var isShowingScanner = false

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isJoined {
                    if viewModel.isGameOver {
                        gameOverView
                    } else if viewModel.finalPhase != .inactive {
                        finalJeffpardyView
                    } else if let poll = viewModel.categoryPoll {
                        if UIDevice.current.userInterfaceIdiom == .pad {
                            tabletVote(poll)
                        } else {
                            categoryVotingView(poll)
                        }
                    } else if UIDevice.current.userInterfaceIdiom == .pad {
                        tabletBuzzer
                    } else {
                        buzzerView
                    }
                } else {
                    joinView
                }
            }
            .navigationTitle("")
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .alert(
                "Jeffpardy",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .toolbar {
                if viewModel.isJoined {
                    if let playerURL = AppConfiguration.playerURL(gameCode: viewModel.gameCode) {
                        ToolbarItem(placement: .topBarLeading) {
                            ShareLink(
                                item: playerURL,
                                subject: Text("Join my Jeffpardy game"),
                                message: Text("Join my Jeffpardy game \(viewModel.gameCode).")
                            ) {
                                Label("Invite", systemImage: "square.and.arrow.up")
                            }
                        }
                    } else {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                Task {
                                    await viewModel.disconnect()
                                    onExit()
                                }
                            } label: {
                                Label("Home", systemImage: "chevron.left")
                            }
                        }
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Leave") {
                            Task {
                                await viewModel.disconnect()
                            }
                        }
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            if hasSelectedGame {
                                Task {
                                    await viewModel.disconnect()
                                }
                            } else {
                                onExit()
                            }
                        } label: {
                            Label(
                                hasSelectedGame ? "Game Code" : "Home",
                                systemImage: "chevron.left"
                            )
                        }
                    }
                }
            }
        }
        .keepScreenAwake(viewModel.isJoined && !viewModel.isGameOver)
        .gameInProgress(viewModel.isJoined)
        .onAppear {
            nearbyBrowser.start()
            consumePendingGameCode()
        }
        .onDisappear {
            nearbyBrowser.stop()
        }
        .preference(key: PlayerLobbyActiveKey.self, value: hasSelectedGame)
        .fullScreenCover(isPresented: $isShowingScanner) {
            playerQRScanner
        }
        .onChange(of: pendingGameCode) {
            consumePendingGameCode()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active, hasSelectedGame, viewModel.connectionState != .connecting else {
                return
            }
            Task {
                await viewModel.resumeConnection()
            }
        }
        .onChange(of: viewModel.winnerFeedbackToken) {
            guard viewModel.winnerFeedbackToken > 0 else {
                return
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            AudioServicesPlaySystemSound(1025)
        }
    }

    private var joinView: some View {
        ScrollView {
            VStack(spacing: hasSelectedGame ? 14 : 28) {
                JeffpardyLogo()
                    .frame(maxWidth: hasSelectedGame ? 190 : 300)
                    .padding(.top, hasSelectedGame ? 0 : 16)

                Text(hasSelectedGame ? "WHO'S PLAYING?" : "JOIN A GAME")
                    .font(.title.weight(.black))
                    .tracking(2)
                    .shadow(color: .black, radius: 2, x: 2, y: 2)

                if hasSelectedGame {
                    playerDetailsCard
                } else {
                    gameSelectionCard
                }

                Button {
                    if hasSelectedGame {
                        Task {
                            await viewModel.join()
                        }
                    } else {
                        selectGame(viewModel.gameCode)
                    }
                } label: {
                    if viewModel.connectionState == .connecting || viewModel.isJoining {
                        ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity)
                    } else {
                        Label(
                            hasSelectedGame ? "Join Game" : "Continue",
                            systemImage: hasSelectedGame ? "play.fill" : "arrow.right"
                        )
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(JeffpardyPrimaryButtonStyle())
                .frame(maxWidth: 440)
                .disabled(hasSelectedGame ? !viewModel.canJoin : viewModel.gameCode.count != 6)
                .opacity((hasSelectedGame ? viewModel.canJoin : viewModel.gameCode.count == 6) ? 1 : 0.5)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .jeffpardyBackground()
    }

    private var gameSelectionCard: some View {
        JeffpardyCard {
            VStack(spacing: 16) {
                nearbyGames
                labeledDivider("OR")

                Button {
                    isShowingScanner = true
                } label: {
                    Label("Scan Player QR Code", systemImage: "qrcode.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(JeffpardyPrimaryButtonStyle())
                .disabled(!QRScannerView.isSupported)
                .opacity(QRScannerView.isSupported ? 1 : 0.5)

                labeledDivider("OR ENTER CODE")
                CodeField(title: "6-character game code", text: $viewModel.gameCode)
            }
        }
        .frame(maxWidth: 440)
    }

    private var playerDetailsCard: some View {
        JeffpardyCard {
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("GAME CODE")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.55))
                        Text(viewModel.gameCode)
                            .font(.title2.monospaced().weight(.black))
                    }

                    Spacer()

                    Button("Change") {
                        Task {
                            await viewModel.disconnect()
                        }
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(JeffpardyTheme.gold)
                }

                Divider()
                    .overlay(.white.opacity(0.15))

                lobbyRoster

                Divider()
                    .overlay(.white.opacity(0.15))

                if let playerURL = AppConfiguration.playerURL(gameCode: viewModel.gameCode) {
                    ShareLink(
                        item: playerURL,
                        subject: Text("Join my Jeffpardy game"),
                        message: Text("Join my Jeffpardy game \(viewModel.gameCode).")
                    ) {
                        Label("Invite Friends", systemImage: "square.and.arrow.up")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(JeffpardyTheme.gold)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 6)
                    }

                    Divider()
                        .overlay(.white.opacity(0.15))
                }

                Text("TEAM")
                    .font(.caption.weight(.black))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
                TextField(
                    "Team name",
                    text: $viewModel.team,
                    prompt: Text("Team name").foregroundStyle(.white.opacity(0.55))
                )
                .textInputAutocapitalization(.words)
                .textFieldStyle(JeffpardyTextFieldStyle())

                if !viewModel.sortedTeams.isEmpty {
                    Menu {
                        ForEach(viewModel.sortedTeams, id: \.name) { team in
                            Button(team.name) {
                                viewModel.team = team.name
                            }
                        }
                    } label: {
                        Label("Choose an existing team", systemImage: "chevron.down")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(JeffpardyTheme.gold)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                identityChoice
            }
        }
        .frame(maxWidth: 440)
        .disabled(viewModel.isJoining)
        .task(id: viewModel.connectionState) {
            if viewModel.connectionState == .connected {
                await viewModel.loadSavedPlayers()
            }
        }
    }

    private var identityChoice: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("PLAY AS")
                .font(.caption.weight(.black))
                .foregroundStyle(.white.opacity(0.7))

            let layout = tabletType.isAccessibilitySize
                ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
            layout {
                modeButton("Guest", mode: .guest)
                modeButton("Saved player", mode: .saved)
            }

            if viewModel.draft.mode == .guest {
                TextField(
                    "Guest name",
                    text: $viewModel.draft.guestName,
                    prompt: Text("Guest name").foregroundStyle(.white.opacity(0.65))
                )
                .textInputAutocapitalization(.words)
                .textFieldStyle(JeffpardyTextFieldStyle())
            } else {
                savedPlayerChoice
            }
        }
    }

    private func modeButton(_ title: String, mode: JoinDraft.Mode) -> some View {
        let selected = viewModel.draft.mode == mode
        return Button {
            viewModel.draft.mode = mode
        } label: {
            Label(title, systemImage: selected ? "checkmark.circle.fill" : "circle")
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? JeffpardyTheme.boardDark : .white)
                .background(selected ? JeffpardyTheme.gold : .white.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var savedPlayerChoice: some View {
        let draft = viewModel.draft
        switch draft.rosterState {
        case .loading:
            ProgressView("Loading saved players…").tint(.white)
        case .unavailable:
            Text("Saved players are unavailable. Try again or play as a guest.")
            retryRoster
        case .ready where draft.players.isEmpty:
            Text("No saved players in this game. Choose Guest to enter a name.")
            retryRoster
        case .ready:
            if draft.savedID != nil && draft.selectedPlayer == nil {
                Text("That player is no longer available. Choose another player or Guest.")
                    .font(.subheadline)
            }
            Menu {
                Picker("Saved player", selection: Binding(
                    get: { viewModel.draft.selectedPlayer?.id },
                    set: { viewModel.draft.savedID = $0 }
                )) {
                    Text("Choose a player").tag(UUID?.none)
                    ForEach(draft.players) { player in
                        Text(verbatim: player.name).tag(Optional(player.id))
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "person.crop.circle.fill")
                    Text(verbatim: draft.selectedPlayer?.name ?? "Choose a saved player")
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                }
                .font(.headline)
                .foregroundStyle(JeffpardyTheme.gold)
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityHint("Choose a saved player")
        }
    }

    private var retryRoster: some View {
        Button("Retry") { Task { await viewModel.loadSavedPlayers() } }
            .foregroundStyle(JeffpardyTheme.gold)
            .disabled(viewModel.connectionState != .connected)
    }

    private func labeledDivider(_ label: String) -> some View {
        HStack {
            Rectangle()
                .fill(.white.opacity(0.15))
                .frame(height: 1)
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.55))
            Rectangle()
                .fill(.white.opacity(0.15))
                .frame(height: 1)
        }
    }

    private var playerQRScanner: some View {
        NavigationStack {
            ZStack {
                QRScannerView { payload in
                    guard
                        let url = URL(string: payload),
                        let gameCode = AppConfiguration.gameCode(fromPlayerURL: url)
                    else {
                        viewModel.errorMessage = "Scan a Jeffpardy player QR code."
                        return
                    }

                    selectGame(gameCode)
                    isShowingScanner = false
                }
                .ignoresSafeArea()

                VStack {
                    Spacer()
                    JeffpardyCard {
                        Label("SCAN PLAYER QR CODE", systemImage: "qrcode.viewfinder")
                            .font(.headline.weight(.black))
                            .tracking(0.8)
                    }
                    .padding(24)
                    .foregroundStyle(.white)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        isShowingScanner = false
                    }
                }
            }
            .toolbarBackground(JeffpardyTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    private var nearbyGames: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("JOIN A NEARBY GAME")
                .font(.headline.weight(.black))
                .tracking(0.8)

            if nearbyBrowser.games.isEmpty {
                Label("No nearby games found", systemImage: "dot.radiowaves.left.and.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.42))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.black.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityAddTraits(.isStaticText)
            } else {
                ForEach(nearbyBrowser.games) { game in
                    Button {
                        selectGame(game.gameCode)
                    } label: {
                        HStack {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .foregroundStyle(JeffpardyTheme.gold)

                            VStack(alignment: .leading) {
                                Text(game.hostName)
                                    .font(.headline)
                                Text(game.gameCode)
                                    .font(.caption)
                                    .tracking(1)
                            }

                            Spacer()

                            if viewModel.gameCode == game.gameCode {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                        .padding(12)
                        .background(.black.opacity(0.25))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(.white.opacity(0.15), lineWidth: 1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func selectGame(_ gameCode: String) {
        let normalizedCode = gameCode.uppercased()
        Task {
            await viewModel.connectToLobby(gameCode: normalizedCode)
        }
    }

    private func consumePendingGameCode() {
        guard let pendingGameCode else {
            return
        }

        selectGame(pendingGameCode)
        self.pendingGameCode = nil
    }

    private var lobbyRoster: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("CURRENT PLAYERS")
                    .font(.caption.weight(.black))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.65))

                Spacer()

                Label(
                    viewModel.connectionState.label,
                    systemImage: connectionIcon
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(
                    viewModel.connectionState == .connected
                        ? Color.green
                        : Color.white.opacity(0.6)
                )
            }

            if viewModel.sortedTeams.isEmpty {
                Text(
                    lobbyStatusMessage
                )
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.6))
            } else {
                ForEach(viewModel.sortedTeams, id: \.name) { team in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(team.name)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(JeffpardyTheme.gold)
                        Text(team.players.map(\.name).joined(separator: ", "))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.78))
                    }
                }
            }
        }
    }

    private var lobbyStatusMessage: String {
        switch viewModel.connectionState {
        case .connected:
            "No players have joined yet."
        case .connecting, .reconnecting:
            "Reconnecting to the game..."
        case .disconnected:
            "Disconnected. Return to the game-code screen or try again."
        }
    }

    private var buzzerView: some View {
        GeometryReader { geometry in
            if geometry.size.width > geometry.size.height {
                VStack(spacing: 10) {
                    buzzerHeader
                    HStack(alignment: .top, spacing: 20) {
                        buzzerControls
                            .frame(maxWidth: .infinity)
                        playerScoreboard
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        buzzerHeader
                        buzzerControls
                        playerScoreboard
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .jeffpardyBackground()
    }

    private var buzzerHeader: some View {
        HStack(spacing: 16) {
            JeffpardyLogo()
                .frame(maxWidth: 180)

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Label(viewModel.connectionState.label, systemImage: connectionIcon)
                    .foregroundStyle(
                        viewModel.connectionState == .connected
                            ? Color.green
                            : Color.white.opacity(0.65)
                    )
                Text(viewModel.gameCode.uppercased())
                    .font(.headline.weight(.black))
                    .tracking(1.5)
                    .foregroundStyle(JeffpardyTheme.gold)
            }
            .font(.caption.weight(.bold))
        }
    }

    private var buzzerControls: some View {
        VStack(spacing: 10) {
            Text("\(viewModel.name) • \(viewModel.team)")
                .font(.headline.weight(.black))
                .textCase(.uppercase)
                .tracking(0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Button {
                buzz()
            } label: {
                VStack(spacing: 6) {
                    Text(viewModel.buzzerState.label)
                        .font(.system(size: 38, weight: .black))
                        .minimumScaleFactor(0.5)

                    if case let .winner(_, team, reactionTime) = viewModel.buzzerState {
                        Text("\(team) • \(reactionTime) ms")
                            .font(.subheadline.weight(.bold))
                    }
                }
                .foregroundStyle(.white)
                .frame(width: 210, height: 210)
                .background(
                    RadialGradient(
                        colors: [buzzerColor.opacity(0.95), buzzerColor.opacity(0.48)],
                        center: .topLeading,
                        startRadius: 10,
                        endRadius: 210
                    )
                )
                .clipShape(Circle())
                .overlay {
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.9), JeffpardyTheme.gold.opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 7
                        )
                }
                .shadow(color: .black.opacity(0.55), radius: 12, y: 8)
                .shadow(color: buzzerColor.opacity(0.55), radius: 20)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Jeffpardy buzzer")
            .accessibilityHint("Tap when the buzzer turns green")

            Text(buzzerHelp)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.8))
                .frame(minHeight: 36)

            Picker("Handicap", selection: $viewModel.handicap) {
                ForEach(Array(stride(from: 0, through: 300, by: 50)), id: \.self) { value in
                    Text("\(value) ms").tag(value)
                }
            }
            .pickerStyle(.menu)
            .tint(JeffpardyTheme.gold)
        }
    }

    private var playerScoreboard: some View {
        JeffpardyCard {
            VStack(alignment: .leading, spacing: 7) {
                Text(viewModel.isGameOver ? "FINAL SCORES" : "SCORES")
                    .font(.subheadline.weight(.black))
                    .tracking(1)

                if viewModel.sortedTeams.isEmpty {
                    Text("Waiting for other players...")
                        .foregroundStyle(.white.opacity(0.6))
                } else {
                    ForEach(
                        Array(viewModel.sortedTeams.enumerated()),
                        id: \.element.name
                    ) { index, team in
                        HStack(spacing: 8) {
                            if viewModel.isGameOver && index == 0 {
                                Image(systemName: "trophy.fill")
                                    .foregroundStyle(JeffpardyTheme.gold)
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                Text(team.name)
                                    .font(.subheadline.weight(.black))
                                Text(team.players.map(\.name).joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.65))
                            }

                            Spacer()

                            Text((viewModel.scores[team.name] ?? 0).formatted())
                                .font(.headline.monospacedDigit().weight(.black))
                                .foregroundStyle(JeffpardyTheme.gold)
                        }

                        if index < viewModel.sortedTeams.count - 1 {
                            Divider()
                                .overlay(.white.opacity(0.12))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: 520)
    }

    private func categoryVotingView(_ poll: CategoryPoll) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                buzzerHeader
                categoryBallot(poll)
                    .frame(maxWidth: poll.isBoardVote ? 800 : 520)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .jeffpardyBackground()
    }

    private func categoryBallot(_ poll: CategoryPoll, viewport: CGSize = .zero) -> some View {
        CategoryBallotView(
            poll: poll,
            deadline: viewModel.categoryPollDeadline,
            isConnected: viewModel.connectionState == .connected,
            isSubmitting: viewModel.isSubmittingCategoryBallot,
            isRecovering: viewModel.isRecoveringCategoryBallot,
            message: viewModel.categoryBallotMessage,
            viewport: viewport
        ) { optionID in
            Task {
                await viewModel.submitCategoryBallot(pollID: poll.id, optionID: optionID)
            }
        }
        .id(poll.id)
    }

    private var finalJeffpardyView: some View {
        ScrollView {
            VStack(spacing: 14) {
                buzzerHeader

                Text("FINAL JEFFPARDY")
                    .font(.title2.weight(.black))
                    .tracking(1.5)

                JeffpardyCard {
                    VStack(spacing: 14) {
                        Text("\(viewModel.name) • \(viewModel.team)")
                            .font(.headline.weight(.black))

                        if viewModel.finalWager == nil {
                            Text("ENTER YOUR WAGER")
                                .font(.headline.weight(.black))
                            Text("You may wager from 0 to \(viewModel.finalMaxWager.formatted()).")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.7))

                            TextField(
                                "",
                                text: $viewModel.finalWagerText,
                                prompt: Text("Wager").foregroundStyle(.white.opacity(0.55))
                            )
                            .keyboardType(.numberPad)
                            .textFieldStyle(JeffpardyTextFieldStyle())

                            Button("Submit Wager") {
                                Task {
                                    await viewModel.submitFinalWager()
                                }
                            }
                            .buttonStyle(JeffpardyPrimaryButtonStyle())
                        } else {
                            Label(
                                "Wager locked: \(viewModel.finalWager?.formatted() ?? "0")",
                                systemImage: "lock.fill"
                            )
                            .font(.headline.weight(.bold))
                            .foregroundStyle(JeffpardyTheme.gold)
                        }

                        Divider()
                            .overlay(.white.opacity(0.15))

                        if viewModel.finalPhase == .wager {
                            Text("Waiting for the host to reveal the clue.")
                                .foregroundStyle(.white.opacity(0.7))
                        } else if viewModel.isFinalResponseSubmitted {
                            Label("Response submitted", systemImage: "checkmark.circle.fill")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.green)
                        } else if viewModel.finalPhase == .ended {
                            Text("Response time has ended.")
                                .font(.headline.weight(.bold))
                        } else {
                            Text("ENTER YOUR RESPONSE")
                                .font(.headline.weight(.black))

                            TextField(
                                "",
                                text: $viewModel.finalResponse,
                                prompt: Text("What is...").foregroundStyle(.white.opacity(0.55))
                            )
                            .textInputAutocapitalization(.sentences)
                            .textFieldStyle(JeffpardyTextFieldStyle())

                            Button("Submit Response") {
                                Task {
                                    await viewModel.submitFinalResponse()
                                }
                            }
                            .buttonStyle(JeffpardyPrimaryButtonStyle())
                        }
                    }
                }
                .frame(maxWidth: 520)

                playerScoreboard
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .jeffpardyBackground()
    }

    private var gameOverView: some View {
        VStack(spacing: 24) {
            buzzerHeader

            Spacer()

            Text("FINAL SCORES")
                .font(.title.weight(.black))
                .tracking(1.5)

            playerScoreboard

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .jeffpardyBackground()
    }

    private var buzzerColor: Color {
        switch viewModel.buzzerState {
        case .inactive:
            JeffpardyTheme.inactive
        case .ready:
            .green
        case .submitted:
            JeffpardyTheme.gold
        case .locked:
            .red
        case .winner:
            .purple
        }
    }

    private var buzzerHelp: String {
        switch viewModel.buzzerState {
        case .inactive:
            "Wait for the buzzer to activate."
        case .ready:
            "Tap now!"
        case .submitted:
            "Buzz sent. Waiting for the result."
        case .locked:
            "Too early. Try again when the buzzer turns green."
        case let .winner(name, _, _):
            "\(name) buzzed first."
        }
    }

    private var connectionIcon: String {
        switch viewModel.connectionState {
        case .connected:
            "wifi"
        case .connecting, .reconnecting:
            "arrow.triangle.2.circlepath"
        case .disconnected:
            "wifi.slash"
        }
    }

    private func buzz() {
        let feedback = UIImpactFeedbackGenerator(style: .heavy)
        feedback.impactOccurred()
        Task {
            await viewModel.buzz()
        }
    }
}

private extension PlayerView {
    var tabletBuzzer: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let wide = w > h && w >= 890 && !tabletType.isAccessibilitySize
            let diameter = max(150, min(wide ? w * 0.39 : w * 0.68, h * (wide ? 0.52 : 0.38), 490))
            let layout = wide ? AnyLayout(HStackLayout(spacing: 42)) : AnyLayout(VStackLayout(spacing: 26))
            ScrollView {
                VStack(spacing: 18) {
                    buzzerHeader
                    layout {
                        VStack(spacing: 16) {
                            Text(verbatim: "\(viewModel.name) • \(viewModel.team)")
                                .font(.title2.weight(.heavy))
                            Button(action: buzz) {
                                ZStack {
                                    Circle()
                                        .fill(RadialGradient(colors: [buzzerColor, buzzerColor.opacity(0.5)],
                                                             center: .topLeading, startRadius: 0, endRadius: diameter))
                                        .overlay(Circle().stroke(.white.opacity(0.84), lineWidth: 8))
                                        .shadow(color: buzzerColor.opacity(0.55), radius: 22)
                                    Text(verbatim: tabletStatus)
                                        .font(.system(size: diameter * 0.18, weight: .black))
                                        .lineLimit(1).minimumScaleFactor(0.5)
                                        .frame(width: diameter * 0.84)
                                }
                                .frame(width: diameter, height: diameter)
                                .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Jeffpardy buzzer")
                            .accessibilityValue(Text(viewModel.buzzerState.label))
                            .accessibilityHint("Tap when the buzzer turns green")
                            Text(buzzerHelp)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.9))
                            if case let .winner(_, team, time) = viewModel.buzzerState {
                                Text(verbatim: "\(team) • \(time) ms").font(.headline)
                            }
                            Menu {
                                Picker("Handicap", selection: $viewModel.handicap) {
                                    ForEach(Array(stride(from: 0, through: 300, by: 50)), id: \.self) { value in
                                        Text("\(value) ms").tag(value)
                                    }
                                }
                            } label: {
                                Label("Handicap · \(viewModel.handicap) ms", systemImage: "chevron.down")
                                    .font(.headline).frame(minHeight: 48).padding(.horizontal, 18)
                                    .background(.white.opacity(0.08), in: Capsule())
                            }
                            .tint(JeffpardyTheme.gold)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        TabletScores(teams: viewModel.sortedTeams, scores: viewModel.scores,
                                     stack: w < 560 || tabletType.isAccessibilitySize)
                    }
                    .frame(maxWidth: wide ? 1380 : 890, minHeight: max(0, h - 132))
                }
                .padding(.horizontal, w > 700 ? 36 : 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .jeffpardyBackground()
    }

    var tabletStatus: String {
        switch viewModel.buzzerState {
        case .winner: "WINNER"
        case .submitted: "SENT"
        default: viewModel.buzzerState.label
        }
    }

    func tabletVote(_ poll: CategoryPoll) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 12) {
                    buzzerHeader
                    categoryBallot(poll, viewport: geo.size)
                        .frame(maxWidth: 1300, minHeight: max(0, geo.size.height - 130))
                }
                .padding(.horizontal, geo.size.width > 680 ? 34 : 14)
                .padding(.vertical, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .jeffpardyBackground()
    }
}

private struct TabletScores: View {
    let teams: [Team]
    let scores: [String: Int]
    let stack: Bool

    var body: some View {
        JeffpardyCard(padding: stack ? 16 : 26) {
            VStack(alignment: .leading, spacing: 14) {
                Label("STANDINGS", systemImage: "list.number")
                    .font(.title2.weight(.black)).tracking(1)
                    .accessibilityAddTraits(.isHeader)
                if teams.isEmpty { Text("Waiting for other players…") }
                ForEach(teams, id: \.name) { team in
                    Divider().overlay(.white.opacity(0.25))
                    let layout = stack ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                       : AnyLayout(HStackLayout(spacing: 16))
                    layout {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: team.name).font(.title2.weight(.bold))
                            Text(verbatim: team.players.map(\.name).joined(separator: ", "))
                                .font(.body).foregroundStyle(.white.opacity(0.8))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text((scores[team.name] ?? 0).formatted())
                            .font(.title.monospacedDigit().weight(.black))
                            .foregroundStyle(JeffpardyTheme.gold)
                            .layoutPriority(1)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 58)
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CategoryBallotView: View {
    let poll: CategoryPoll
    let deadline: ContinuousClock.Instant
    let isConnected: Bool
    let isSubmitting: Bool
    let isRecovering: Bool
    let message: String?
    let viewport: CGSize
    let submit: (String) -> Void

    @State private var selection: String?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    private var tablet: Bool { viewport.width > 0 }
    private var result: Bool { poll.acceptedOptionId != nil || poll.status == .confirmed }
    private var spacious: Bool { viewport.height >= 960 }
    private var rowHeight: CGFloat {
        guard tablet else { return 0 }
        let reserve: CGFloat = result ? 430 : 480
        return min(120, max(44, (viewport.height - reserve) / 6))
    }

    private var categoryFont: Font {
        guard tablet else { return .subheadline }
        guard spacious else { return .title3 }
        return result ? .title : .title2
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let now = ContinuousClock.now
            let isOpen = poll.status == .open && now < deadline
            let remaining = now.duration(to: deadline).components
            let seconds = remaining.seconds + (remaining.attoseconds > 0 ? 1 : 0)

            VStack(spacing: tablet && spacious ? 26 : 12) {
                Text(poll.isBoardVote ? "CHOOSE A SUPER JEFFPARDY BOARD" : "CATEGORY VOTE")
                    .font((tablet ? Font.largeTitle : .title2).weight(.black))
                    .lineLimit(poll.isBoardVote ? 4 : nil)
                    .minimumScaleFactor(poll.isBoardVote ? 0.7 : 1)
                    .tracking(1.5)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                if poll.status == .confirmed, let winners = poll.winnerIds {
                    Label(poll.isBoardVote ? "Winning board" : "Winning categories", systemImage: "trophy.fill")
                        .font(tablet ? .title2.bold() : .headline)
                        .foregroundStyle(JeffpardyTheme.gold)
                    ForEach(winners, id: \.self) { id in
                        if let option = poll.options.first(where: { $0.id == id }) {
                            optionCard(option, selectable: false)
                        }
                    }
                } else if isOpen {
                    Label("Voting closes in \(seconds)s", systemImage: "timer")
                        .font(tablet ? .title2.bold() : nil)
                        .monospacedDigit()
                        .foregroundStyle(JeffpardyTheme.gold)
                        .accessibilityLabel("\(seconds) seconds left to vote")
                } else {
                    Text(poll.isBoardVote ? "Waiting for the host to confirm the board."
                                          : "Waiting for the host to confirm the winners.")
                        .multilineTextAlignment(.center)
                }

                if let receipt = poll.acceptedOptionId {
                    Label("Vote accepted for \(poll.label(for: receipt) ?? receipt)", systemImage: "checkmark.circle.fill")
                        .font(tablet ? .title2.bold() : .headline)
                        .foregroundStyle(.green)
                    if poll.isBoardVote, poll.status != .confirmed,
                       let option = poll.options.first(where: { $0.id == receipt }) {
                        optionCard(option, selectable: false)
                    }
                } else if isRecovering || isSubmitting || !isConnected {
                    ProgressView(!isConnected ? "Reconnecting…" : isSubmitting ? "Submitting vote…" : "Checking vote…")
                        .tint(.white)
                } else if poll.canSubmit(at: now, deadline: deadline) {
                    ballot
                } else if isOpen {
                    Text("Rejoin the game to vote.")
                }

                if let message, !isRecovering {
                    Text(message).font(.subheadline)
                }
            }
        }
    }

    private var ballot: some View {
        let sideBySide = poll.isBoardVote && (tablet ? viewport.width >= 740 : sizeClass == .regular) && !typeSize.isAccessibilitySize
        let layout = sideBySide ? AnyLayout(HStackLayout(alignment: .top, spacing: 14))
                                : AnyLayout(VStackLayout(spacing: 10))
        return VStack(spacing: tablet && spacious ? 26 : 12) {
            layout {
                ForEach(poll.options) { option in
                    Button {
                        selection = option.id
                    } label: {
                        optionCard(option, selectable: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == option.id ? .isSelected : [])
                }
            }

            Button {
                if let selection { submit(selection) }
            } label: {
                if tablet {
                    Text("Submit Vote").font(.title2.bold()).frame(minWidth: 180)
                } else {
                    Text("Submit Vote")
                }
            }
            .buttonStyle(JeffpardyPrimaryButtonStyle())
            .disabled(selection == nil)
            .opacity(selection == nil ? 0.5 : 1)
        }
    }

    private func optionCard(_ option: CategoryPoll.Option, selectable: Bool) -> some View {
        let selected = selectable && selection == option.id
        let shape = RoundedRectangle(cornerRadius: 14)
        return VStack(alignment: .leading, spacing: tablet ? 0 : 6) {
            HStack {
                Text(poll.label(for: option.id) ?? option.title)
                    .font((tablet ? Font.title : .headline).weight(.black))
                    .foregroundStyle(JeffpardyTheme.gold)
                Spacer(minLength: 4)
                if selectable {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? JeffpardyTheme.gold : .white.opacity(0.65))
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, tablet ? 10 : 0)
            if poll.isBoardVote, let titles = option.titles {
                Divider().overlay(.white.opacity(0.2))
                ForEach(titles.indices, id: \.self) { index in
                    if tablet && index > 0 {
                        Divider().overlay(.white.opacity(0.18))
                    }
                    Text(titles[index])
                        .font(categoryFont.weight(.bold))
                        .frame(minHeight: rowHeight, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, tablet && viewport.width > 640 ? 26 : 16)
        .padding(.vertical, 12)
        .frame(maxWidth: tablet && result ? 890 : .infinity, minHeight: 44, alignment: .leading)
        .background(selected ? JeffpardyTheme.boardLight : .black.opacity(0.32), in: shape)
        .overlay(shape.stroke(
            JeffpardyTheme.gold.opacity(selected || (tablet && result) ? 1 : 0.38),
            lineWidth: selected ? (tablet ? 4 : 2) : 1
        ))
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    PlayerView(pendingGameCode: .constant(nil), onExit: {})
}
