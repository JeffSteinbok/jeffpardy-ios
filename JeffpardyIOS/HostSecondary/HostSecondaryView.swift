import AVFoundation
import SwiftUI
import UIKit

struct HostSecondaryView: View {
    var pairing: HostPairing? = nil
    let onExit: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var scannedPairing: HostPairing?
    private var activePairing: HostPairing? { pairing ?? scannedPairing }
    private var gameCode: String { activePairing?.gameCode ?? "" }

    @State private var localErrorMessage: String?
    @StateObject private var nearbyAdvertiser = NearbyGameAdvertiser()
    @StateObject private var viewModel = HostSecondaryViewModel()

    private static let buzzerResultsHeight: CGFloat = 86

    var body: some View {
        NavigationStack {
            Group {
                if gameCode.isEmpty {
                    scannerView
                        .task(id: scenePhase) {
                            guard scenePhase == .active else { return }
                            if QRScannerView.hasScannerHardware,
                               AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                                _ = await AVCaptureDevice.requestAccess(for: .video)
                            }
                            cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
                        }
                } else {
                    nativeDisplay
                }
            }
            .task(id: activePairing) {
                guard let activePairing else { return }
                nearbyAdvertiser.start(gameCode: activePairing.gameCode)
                await viewModel.connect(gameCode: activePairing.gameCode, hostCode: activePairing.hostCode)
            }
            .keepScreenAwake(!gameCode.isEmpty)
            .gameInProgress(!gameCode.isEmpty)
            .navigationTitle("")
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .alert(
                "Jeffpardy",
                isPresented: Binding(
                    get: {
                        localErrorMessage != nil || viewModel.errorMessage != nil
                    },
                    set: {
                        if !$0 {
                            localErrorMessage = nil
                            viewModel.errorMessage = nil
                        }
                    }
                )
            ) {
                Button("OK", role: .cancel) {
                    localErrorMessage = nil
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(localErrorMessage ?? viewModel.errorMessage ?? "")
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        nearbyAdvertiser.stop()
                        Task {
                            await viewModel.disconnect()
                            onExit()
                        }
                    } label: {
                        Label("Setup", systemImage: "chevron.left")
                    }
                }

                if !gameCode.isEmpty,
                   let playerURL = AppConfiguration.playerURL(gameCode: gameCode) {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(
                            item: playerURL,
                            subject: Text("Join my Jeffpardy game"),
                            message: Text("Join my Jeffpardy game \(gameCode).")
                        ) {
                            Label("Invite", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var scannerView: some View {
        if cameraAccess == .notDetermined && QRScannerView.hasScannerHardware {
            ProgressView("Waiting for camera permission…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .bottom) { JeffpardyAttribution() }
                .jeffpardyBackground()
        } else if cameraAccess == .authorized && QRScannerView.isSupported {
            scannerOverlay
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .safeAreaInset(edge: .bottom, spacing: 0) { JeffpardyAttribution() }
                .background {
                    QRScannerView { payload in
                        handleScannedPayload(payload)
                    }
                    .background(.black)
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0.8), location: 0),
                                .init(color: .clear, location: 0.3),
                                .init(color: .clear, location: 0.7),
                                .init(color: .black.opacity(0.85), location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)
                    }
                    .ignoresSafeArea()
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.black.opacity(0.35), for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
        } else {
            VStack(spacing: 0) {
                ViewThatFits(in: .vertical) {
                    scannerUnavailable.fixedSize(horizontal: false, vertical: true)
                    ScrollView { scannerUnavailable }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                JeffpardyAttribution()
            }
            .jeffpardyBackground()
        }
    }

    private var scannerUnavailable: some View {
        VStack(spacing: verticalSizeClass == .compact ? 12 : 28) {
            JeffpardyLogo()
                .frame(maxWidth: verticalSizeClass == .compact ? 170 : 330)

            JeffpardyCard {
                VStack(spacing: 14) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: verticalSizeClass == .compact ? 32 : 52, weight: .bold))
                        .foregroundStyle(JeffpardyTheme.gold)
                    Text("CAMERA SCANNING UNAVAILABLE")
                        .font(.headline.weight(.black))
                    Text(cameraAccess == .denied
                        ? "Allow camera access for Jeffpardy in Settings to scan the private host QR code."
                        : "Use a device with an available camera to scan the private host QR code.")
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
            }
        }
        .padding(24)
    }

    @ViewBuilder
    private var scannerOverlay: some View {
        if verticalSizeClass == .compact {
            HStack(alignment: .top, spacing: 0) {
                JeffpardyLogo()
                    .frame(maxWidth: 170)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 150)
                scannerInstructions
                    .frame(maxWidth: 300)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            VStack(spacing: 0) {
                JeffpardyLogo()
                    .frame(maxWidth: 300)
                    .frame(maxHeight: .infinity, alignment: .top)
                Spacer(minLength: 150)
                scannerInstructions
                    .frame(maxWidth: 440, maxHeight: .infinity, alignment: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var scannerInstructions: some View {
        JeffpardyCard {
            ViewThatFits(in: .vertical) {
                instructionLabel.fixedSize(horizontal: false, vertical: true)
                ScrollView { instructionLabel }
            }
        }
        .foregroundStyle(.white)
    }

    private var instructionLabel: some View {
        HStack(spacing: 14) {
            if verticalSizeClass != .compact && !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(JeffpardyTheme.gold)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("SCAN HOST QR CODE")
                    .font(.headline.weight(.black))
                    .tracking(0.8)
                Text("Point the camera at the secondary-window code.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }
        }
    }

    private var nativeDisplay: some View {
        VStack(spacing: 14) {
            HStack {
                Label(
                    viewModel.connectionState.label.uppercased(),
                    systemImage: connectionIcon
                )
                .font(.caption.weight(.black))
                .tracking(0.7)
                .foregroundStyle(
                    viewModel.isConnected
                        ? Color.green
                        : Color.white.opacity(0.65)
                )

                Spacer()

                Text(gameCode)
                    .font(.headline.weight(.black))
                    .tracking(1.5)
                    .foregroundStyle(JeffpardyTheme.gold)
            }

            displayContent

            if isShowingClue && !viewModel.isFinalRound && !viewModel.isDailyDouble {
                buzzerResults
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .jeffpardyBackground()
    }

    private var isShowingClue: Bool {
        if case .clue = viewModel.displayState {
            return true
        }
        return false
    }

    @ViewBuilder
    private var displayContent: some View {
        switch viewModel.displayState {
        case .waiting:
            VStack(spacing: 14) {
                JeffpardyLogo()
                    .frame(maxWidth: 280)
                    .padding(.top, 8)
                Text(
                    viewModel.isConnected
                        ? "Waiting for the host to start the round"
                        : "Connecting to the game"
                )
                .font(.headline.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.75))
                rosterSummary
                Spacer()
            }

        case let .round(round):
            ScrollView {
                HostRoundGrid(round: round)
                    .padding(.vertical, 2)
            }
            .scrollBounceBehavior(.basedOnSize)

        case let .clue(clue) where viewModel.isFinalRound:
            FinalReadingView(
                clue: clue.clue,
                response: clue.question.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            .id(clue.clue)

        case let .clue(clue):
            HostReadingLayout {
                Text(clue.clue)
                    .font(.system(size: 34, weight: .bold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 900)
                    .padding(.vertical, 8)
            } answer: {
                answerPanel(for: clue)
            }
            .id(clue.clue)
            .privacySensitive()
        }
    }

    /// The answer sits in its own panel below the clue, sized to its own content so a long
    /// clue scrolls instead of pushing it off-screen. The host needs it the moment the clue
    /// goes up, not once a buzz resolves.
    @ViewBuilder
    private func answerPanel(for clue: HostClue) -> some View {
        let answer = clue.question
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if !answer.isEmpty {
            JeffpardyCard {
                VStack(spacing: 6) {
                    Text("ANSWER")
                        .font(.caption.weight(.black))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.6))

                    Text(answer)
                        .font(.system(size: 30, weight: .heavy))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(JeffpardyTheme.gold)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: 900)
                }
                .frame(maxWidth: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var rosterSummary: some View {
        JeffpardyCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("PLAYERS")
                    .font(.caption.weight(.black))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.6))

                if viewModel.teams.isEmpty {
                    Text("No players have joined yet.")
                        .foregroundStyle(.white.opacity(0.65))
                } else {
                    ForEach(
                        viewModel.teams.values.sorted { $0.name < $1.name },
                        id: \.name
                    ) { team in
                        Text(
                            "\(team.name): \(team.players.map(\.name).joined(separator: ", "))"
                        )
                        .font(.headline)
                    }
                }
            }
            .frame(maxWidth: 520, alignment: .leading)
        }
    }

    /// Always occupies the same height, empty or not, so the clue above it does not jump
    /// when the first buzz lands.
    private var buzzerResults: some View {
        HStack(spacing: 12) {
            if viewModel.topBuzzers.isEmpty {
                Text("WAITING FOR BUZZ-INS")
                    .font(.caption.weight(.black))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.3))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ForEach(Array(viewModel.topBuzzers.enumerated()), id: \.offset) {
                    index,
                    attempt in
                    VStack(spacing: 4) {
                        Text(index == 0 ? "WINNER" : "#\(index + 1)")
                            .font(.caption.weight(.black))
                            .foregroundStyle(JeffpardyTheme.gold)
                        Text(attempt.player.name)
                            .font(.headline.weight(.black))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("\(attempt.player.team) • \(attempt.time) ms")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.black.opacity(index == 0 ? 0.45 : 0.25))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(
                                index == 0
                                    ? JeffpardyTheme.gold
                                    : Color.white.opacity(0.15),
                                lineWidth: index == 0 ? 2 : 1
                            )
                    }
                }
            }
        }
        .frame(height: Self.buzzerResultsHeight)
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

    private func handleScannedPayload(_ payload: String) {
        guard let url = URL(string: payload), let scanned = HostPairing(scan: url) else {
            localErrorMessage = "Scan a Jeffpardy Host Secondary QR code."
            return
        }
        scannedPairing = scanned
    }
}

#Preview {
    HostSecondaryView(onExit: {})
}

/// Reserve space for both texts even when either one needs to scroll.
struct HostReadingLayout<Clue: View, Answer: View>: View {
    @ViewBuilder let clue: Clue
    @ViewBuilder let answer: Answer

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            if size.height < 240 && size.width > size.height {
                HStack(spacing: 16) {
                    scrolling(clue)
                    scrolling(answer)
                }
            } else {
                VStack(spacing: 16) {
                    scrolling(clue)
                    ViewThatFits(in: .vertical) {
                        answer.fixedSize(horizontal: false, vertical: true)
                        scrolling(answer)
                    }
                    .frame(maxHeight: size.height * 0.5)
                }
            }
        }
    }

    private func scrolling(_ content: some View) -> some View {
        ScrollView {
            content.frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct FinalReadingView: View {
    let clue: String
    let response: String
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let portrait = proxy.size.height > width
            let inset = min(44, width * 0.055)
            let size = min(portrait ? 74 : 56, max(29, width * 0.076))
            let gap = min(portrait ? 64 : 32, max(22, width * 0.064))
            let prompt = VStack(spacing: gap * 0.42) {
                heading("FINAL CLUE", size)
                Text(verbatim: clue)
                    .font(.system(size: size * scale, weight: .bold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, inset)

            let answer = JeffpardyCard(padding: inset) {
                VStack(spacing: gap * 0.36) {
                    heading("CORRECT RESPONSE", size)
                    Text(verbatim: response)
                        .font(.system(size: size * 0.86 * scale, weight: .heavy))
                        .foregroundStyle(JeffpardyTheme.gold)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }

            ViewThatFits(in: .vertical) {
                VStack(spacing: gap) {
                    prompt
                    if !response.isEmpty { answer }
                }
                .padding(.vertical, gap * 0.5)
                .fixedSize(horizontal: false, vertical: true)

                HostReadingLayout {
                    prompt
                } answer: {
                    if !response.isEmpty { answer }
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .privacySensitive()
    }

    private func heading(_ title: String, _ size: CGFloat) -> some View {
        Text(verbatim: title)
            .font(.system(size: max(15, size * 0.35) * scale, weight: .heavy))
            .tracking(1.8)
            .foregroundStyle(.white.opacity(0.8))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
