import AVFoundation
import Combine

@MainActor
final class PlayerPlayback: ObservableObject {
    @Published private(set) var intro: AVPlayer?
    @Published var muted = false {
        didSet { player?.isMuted = muted }
    }

    private var player: AVPlayer?
    private var readiness: NSKeyValueObservation?
    private var expiry: Task<Void, Never>?

    func stop() {
        expiry?.cancel()
        expiry = nil
        readiness = nil
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        intro = nil
    }

    func replace(with event: PlayerCue, from hub: URL, feed: PlayerFeed) {
        stop()
        guard let url = event.asset(at: hub), let elapsed = feed.offset(for: event) else { return }

        let item = AVPlayerItem(url: url)
        let current = AVPlayer(playerItem: item)
        current.isMuted = muted
        current.allowsExternalPlayback = false
        player = current
        if event.cue == "intro" { intro = current }

        expiry = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(event.durationMs - elapsed))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
        readiness = item.observe(\.status, options: [.initial, .new]) { [weak self, weak current] _, _ in
            Task { @MainActor in
                guard let self, let current, self.player === current,
                      let item = current.currentItem, item.status != .unknown,
                      self.readiness != nil else { return }
                self.readiness = nil
                guard item.status == .readyToPlay, let ms = feed.offset(for: event) else {
                    self.stop()
                    return
                }
                let position = CMTime(value: ms, timescale: 1000)
                guard await current.seek(to: position, toleranceBefore: .zero, toleranceAfter: .zero),
                      self.player === current, feed.offset(for: event) != nil else { return }
                current.play()
            }
        }
    }
}
