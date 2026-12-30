import AudioToolbox
import AVFoundation
import MediaPlayer
import SwiftUI

/// Plays sounds while the app is open. It keeps going in the background, so swiping home does not help.
@MainActor
final class SoundPlayer: ObservableObject {
    static let shared = SoundPlayer()
    @Published private(set) var playing: String?
    private var player: AVAudioPlayer?
    private var buzz: Timer?

    func play(_ file: String, loop: Bool = true, buzzing: Bool = false) {
        if playing == file, player?.isPlaying == true { return }
        stop()
        let parts = file.split(separator: ".").map(String.init)
        guard parts.count == 2, let url = Bundle.main.url(forResource: parts[0], withExtension: parts[1]) else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = loop ? -1 : 0
            p.play()
            player = p
            playing = file
        } catch { return }
        if buzzing {
            buzz = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: true) { _ in
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
        }
    }

    /// Phone calls and Siri can stop the sound. This starts it again.
    func nudge() {
        guard let p = player, !p.isPlaying else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        p.play()
    }

    var audible: Bool { player?.isPlaying == true }

    /// Stops only if this file is the one playing, so a closing screen cannot silence the alarm.
    func stop(_ file: String) { if playing == file { stop() } }

    func stop() {
        player?.stop()
        player = nil
        playing = nil
        buzz?.invalidate()
        buzz = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Puts the volume back up when it is turned down during an alarm.
struct VolumeKeeper: UIViewRepresentable {
    /// Changes every second, which makes SwiftUI check the volume again.
    var tick: Int
    var level: Float = 0.9
    func makeUIView(context: Context) -> MPVolumeView {
        let v = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 10, height: 10))
        v.alpha = 0.01
        return v
    }
    func updateUIView(_ view: MPVolumeView, context: Context) {
        let level = level
        DispatchQueue.main.async {
            guard AVAudioSession.sharedInstance().outputVolume < level - 0.05,
                  let slider = view.subviews.compactMap({ $0 as? UISlider }).first else { return }
            slider.value = level
            slider.sendActions(for: .valueChanged)
        }
    }
}
