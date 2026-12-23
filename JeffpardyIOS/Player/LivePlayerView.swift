import AVFoundation
import SwiftUI

struct LivePlayerView: View {
    @ObservedObject var model: PlayerViewModel
    @ObservedObject var playback: PlayerPlayback
    let feed: PlayerFeed
    let buzzerColor: Color
    let buzz: () -> Void

    var body: some View {
        GeometryReader { bounds in
            let landscape = bounds.size.width > bounds.size.height
            VStack(spacing: 6) {
                PlayerScores(model: model)
                if let intro = playback.intro, model.buzzerState == .inactive {
                    WelcomeVideo(player: intro)
                } else if let view = feed.view, view.phase == "Board",
                          let columns = view.board, model.buzzerState == .inactive {
                    if landscape {
                        board(columns)
                    } else {
                        Spacer()
                        Image(systemName: "rotate.right").font(.largeTitle)
                        Text("Turn your device sideways to see the board.")
                            .font(.headline)
                        Spacer()
                    }
                } else {
                    let layout = landscape ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
                    layout {
                        if feed.view != nil { PlayerPresentation(feed: feed) }
                        Button(action: buzz) {
                            VStack {
                                Text(model.buzzerState.label)
                                    .font(.system(size: 34, weight: .black))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.45)
                                if case let .winner(_, team, ms) = model.buzzerState {
                                    Text("\(team) • \(ms) ms").font(.caption.bold())
                                } else {
                                    Text(model.team).font(.headline)
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(buzzerColor.gradient, in: RoundedRectangle(cornerRadius: 20))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.6), lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Tap when the buzzer turns green")
                        .frame(width: landscape ? min(220, bounds.size.width * 0.28) : nil,
                               height: landscape ? nil : min(200, bounds.size.height * 0.32))
                    }
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(6)
        .foregroundStyle(.white)
        .background(JeffpardyTheme.chrome.ignoresSafeArea())
    }

    private func board(_ columns: [PlayerProjection.Column]) -> some View {
        GeometryReader { bounds in
            let titleHeight = bounds.size.height * 0.28
            HStack(spacing: 2) {
                ForEach(columns.indices, id: \.self) { index in
                    let column = columns[index]
                    VStack(spacing: 2) {
                        Text(column.title.uppercased())
                            .font(.headline.weight(.black))
                            .lineLimit(3)
                            .minimumScaleFactor(0.45)
                            .padding(2)
                            .frame(maxWidth: .infinity)
                            .frame(height: titleHeight)
                            .background(JeffpardyTheme.board.gradient)
                        ForEach(column.values.indices, id: \.self) { row in
                            Text(column.values[row].map(String.init) ?? "")
                                .font(.title2.weight(.black))
                                .foregroundStyle(JeffpardyTheme.gold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.4)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(JeffpardyTheme.board)
                        }
                    }
                }
            }
        }
        .shadow(color: .black, radius: 1, x: 1, y: 1)
        .background(.black)
    }
}

struct PlayerScores: View {
    @ObservedObject var model: PlayerViewModel

    var body: some View {
        let names = Set(model.teams.values.map(\.name)).union(model.scores.keys).sorted()
        let best = names.map { model.scores[$0] ?? 0 }.max()
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: max(1, min(6, names.count))), spacing: 4) {
            ForEach(names, id: \.self) { team in
                let score = model.scores[team] ?? 0
                let highlighted = model.isGameOver ? score == best : model.feed?.view?.team == team
                VStack(spacing: 1) {
                    indicator(team)
                    Text(team.uppercased()).font(.subheadline.weight(.black))
                        .lineLimit(2)
                        .frame(height: 24)
                    Divider().overlay(.white.opacity(0.25))
                    Text(String(score)).font(.title3.weight(.black))
                        .foregroundStyle(score < 0 ? Color.red : JeffpardyTheme.gold)
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.4)
                .multilineTextAlignment(.center)
                .padding(.bottom, 2)
                .background(JeffpardyTheme.board.gradient)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7)
                    .stroke(highlighted ? JeffpardyTheme.gold : .white.opacity(0.18), lineWidth: 2))
            }
        }
    }

    private func indicator(_ team: String) -> some View {
        var name = ""
        var tint = Color.white.opacity(0.15)
        if let view = model.feed?.view, view.phase == "FinalTally", view.team == team, let correct = view.correct {
            tint = correct ? .green : .red
        } else if case let .winner(player, winner, _) = model.buzzerState, team == winner {
            name = player
            tint = .red
        } else if model.buzzerState == .ready {
            tint = .green
        }
        return Text(name).font(.caption2.bold()).lineLimit(1)
            .frame(maxWidth: .infinity).frame(height: name.isEmpty ? 6 : 14)
            .background(tint)
    }
}

struct PlayerPresentation: View {
    let feed: PlayerFeed

    var body: some View {
        if let view = feed.view {
            VStack(spacing: 6) {
                Text(view.round == 2 ? "FINAL JEFFPARDY" : view.round == 1 ? "SUPER JEFFPARDY" : "JEFFPARDY")
                    .font(.caption.bold()).tracking(2)
                if view.dailyDouble == true || view.phase == "DailyDouble" {
                    Text("DAILY DOUBLE").font(.title.bold()).foregroundStyle(JeffpardyTheme.gold)
                    if let team = view.team { Text(team) }
                }
                if let category = view.category {
                    Text(category.uppercased() + (view.value.map { " · \($0)" } ?? ""))
                        .font(.headline.weight(.black))
                } else if view.phase == "CategoryReveal" {
                    Text("CATEGORIES")
                } else if view.phase == "Intermission" {
                    Text("INTERMISSION")
                } else if view.phase == "EndGame" {
                    Text("Thanks for playing!")
                }
                if let clue = view.publicClue { Text(clue).font(.title2.bold()) }
                if let answer = view.publicAnswer {
                    Text(answer).font(.title2.bold()).foregroundStyle(JeffpardyTheme.gold)
                }
                if view.phase == "FinalTally" {
                    Text((view.team ?? "Scoring") + " · " + (view.correct.map { $0 ? "Correct" : "Incorrect" } ?? "Under review"))
                }
                if let deadline = feed.deadline {
                    TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                        let ms = max(0, ContinuousClock.now.duration(to: deadline).millisecondsValue)
                        ProgressView(value: Double(ms), total: Double(max(1, view.remainingMs ?? 1))) {
                            Text("\((ms + 999) / 1000) s").monospacedDigit()
                        }
                        .tint(JeffpardyTheme.gold)
                    }
                }
            }
            .minimumScaleFactor(0.55)
            .multilineTextAlignment(.center)
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(JeffpardyTheme.board.gradient, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct WelcomeVideo: UIViewRepresentable {
    let player: AVPlayer
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }
    func makeUIView(context: Context) -> Surface { Surface() }
    func updateUIView(_ surface: Surface, context: Context) {
        (surface.layer as? AVPlayerLayer)?.player = player
    }
}

struct PlayerMuteButton: View {
    @ObservedObject var playback: PlayerPlayback
    var body: some View {
        Button {
            playback.muted.toggle()
        } label: {
            Label(playback.muted ? "Unmute" : "Mute", systemImage: playback.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
        }
    }
}
