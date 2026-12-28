import AVFAudio
import Foundation

/// Keep player setup and audio device startup off the keyboard event path.
final class ActivationSound {
    static var resourceURL: URL? {
        let bundle = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
        return bundle.url(forResource: "Leader", withExtension: "wav")
    }

    private let queue = DispatchQueue(label: "dev.yasin.prelude.activation-sound", qos: .userInitiated)
    private var player: AVAudioPlayer?

    init() {
        queue.async { [self] in
            guard let url = Self.resourceURL else { return }
            player = try? AVAudioPlayer(contentsOf: url)
        }
    }

    func play() {
        queue.async { [self] in
            guard let player else { return }
            player.currentTime = 0
            player.play()
        }
    }
}
