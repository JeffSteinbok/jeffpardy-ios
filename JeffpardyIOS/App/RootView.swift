import SwiftUI

struct RootView: View {
    private enum AppDestination {
        case chooser
        case player
        case hostSetup
        case host(HostPairing?)
    }

    @State private var destination = AppDestination.chooser
    @State private var pendingGameCode: String?
    @State private var playerLobbyActive = false
    @State private var isGameInProgress = false

    var body: some View {
        Group {
            switch destination {
            case .chooser:
                roleChooser
            case .player:
                PlayerView(
                    pendingGameCode: $pendingGameCode,
                    onExit: { destination = .chooser }
                )
            case .hostSetup:
                hostSetup
            case let .host(pairing):
                HostSecondaryView(
                    pairing: pairing,
                    onExit: { destination = .hostSetup }
                )
            }
        }
        .transition(.opacity)
        .onPreferenceChange(PlayerLobbyActiveKey.self) { playerLobbyActive = $0 }
        .onGameInProgressChange { isGameInProgress = $0 }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsRootAttribution {
                VStack(spacing: 0) {
                    if case .chooser = destination {
                        Link(destination: AppConfiguration.baseURL.appending(path: "ios/privacy")) {
                            Text("Privacy Policy")
                                .font(.footnote.weight(.semibold))
                                .underline()
                                .foregroundStyle(JeffpardyTheme.gold)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                    }
                    JeffpardyAttribution()
                }
            }
        }
        .environment(\.font, .system(.body, design: .default))
        .onOpenURL { url in
            if url.scheme?.lowercased() == "jeffpardy" {
                // Already scanning, connecting or displaying a host game.
                if case .host = destination { return }
                guard AppConfiguration.shouldOpenHostScanner(
                    url, sessionActive: isGameInProgress || playerLobbyActive || pendingGameCode != nil
                ) else { return }
                destination = .host(nil)
            } else if let pairing = HostPairing(universalLink: url) {
                pendingGameCode = nil
                destination = .host(pairing)
            } else if let gameCode = AppConfiguration.gameCode(fromPlayerURL: url) {
                pendingGameCode = gameCode
                destination = .player
            }
        }
    }

    private var showsRootAttribution: Bool {
        // The host scanner reserves its footer inside its NavigationStack.
        if case .host = destination { return false }
        return !isGameInProgress
    }

    private var roleChooser: some View {
        ZStack(alignment: .top) {
            JeffpardyLogo()
                .frame(maxWidth: 300)
                .padding(.top, 16)

            VStack(spacing: 20) {
                Text("Host a game on another screen, or join as a player.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)

                VStack(spacing: 16) {
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            destination = .player
                        }
                    } label: {
                        Label("Play a Game", systemImage: "hand.tap.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(JeffpardyPrimaryButtonStyle())

                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            destination = .hostSetup
                        }
                    } label: {
                        Label("Host a Game", systemImage: "tv.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(JeffpardyPrimaryButtonStyle())
                }
            }
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .jeffpardyBackground()
    }

    private var hostSetup: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    JeffpardyLogo()
                        .frame(maxWidth: 300)
                        .padding(.top, 16)

                    Text("HOST A GAME")
                        .font(.title2.weight(.black))
                        .fontWidth(.condensed)
                        .tracking(2)
                        .shadow(color: .black, radius: 2, x: 2, y: 2)

                    JeffpardyCard {
                        VStack(alignment: .leading, spacing: 12) {
                            instruction(
                                number: 1,
                                title: "Start the game",
                                detail: "Open the Jeffpardy website on a computer or tablet and set up your game."
                            )

                            Link(destination: AppConfiguration.baseURL) {
                                Label(
                                    "Open \(AppConfiguration.baseURL.host ?? "Jeffpardy")",
                                    systemImage: "safari"
                                )
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(JeffpardyTheme.gold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            }

                            Divider()
                                .overlay(.white.opacity(0.15))

                            instruction(
                                number: 2,
                                title: "Return to this app",
                                detail: "Once the game is ready, come back here and scan the private Host Secondary QR code."
                            )

                            Divider()
                                .overlay(.white.opacity(0.15))

                            instruction(
                                number: 3,
                                title: "Use this as the Secondary Window",
                                detail: "Rounds, clues, responses, and buzzer results will appear here automatically."
                            )
                        }
                    }
                    .frame(maxWidth: 520)

                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            destination = .host(nil)
                        }
                    } label: {
                        Label("Scan Host Code", systemImage: "qrcode.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(JeffpardyPrimaryButtonStyle())
                    .frame(maxWidth: 520)
                    .disabled(!QRScannerView.isSupported)
                    .opacity(QRScannerView.isSupported ? 1 : 0.5)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .jeffpardyBackground()
            .navigationTitle("")
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        destination = .chooser
                    } label: {
                        Label("Home", systemImage: "chevron.left")
                    }
                }
            }
        }
    }

    private func instruction(
        number: Int,
        title: String,
        detail: String
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.headline.weight(.black))
                .foregroundStyle(JeffpardyTheme.boardDark)
                .frame(width: 34, height: 34)
                .background(JeffpardyTheme.gold)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 5) {
                Text(title.uppercased())
                    .font(.subheadline.weight(.black))
                    .tracking(0.8)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
            }
        }
    }
}

#Preview {
    RootView()
}
