#if canImport(AVFoundation)
import AVFoundation
import Observation
import Rules

/// The game's sound: a short effect for each thing the courier does and each edit to the cards, and
/// music looping under it. Effects are Kenney's (CC0); the music is Eric Matyas's "Ballooning",
/// credited on the app's page in the Settings app (Settings.bundle). Tools/convert_sounds.sh makes the files.
///
/// Uses the ambient audio session, so the ring/silent switch silences it and other apps' audio
/// keeps playing. The player can turn it off; that choice is kept in user defaults.
@MainActor
@Observable
final class Sounds {
    static let shared = Sounds()

    enum Effect: String, CaseIterable {
        case move, turn, pick, drop, lever, blocked, won, place, remove, tap

        var volume: Float {
            switch self {
            case .move: 0.55
            case .turn: 0.35
            case .won: 0.8
            default: 0.7
            }
        }
    }

    var isOn: Bool {
        didSet {
            UserDefaults.standard.set(!isOn, forKey: "PDSoundOff")
            isOn ? startMusic() : stopMusic()
        }
    }

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    /// A few players taken in turn, so quick effects overlap instead of cutting each other off.
    @ObservationIgnored private var voices: [AVAudioPlayerNode] = []
    @ObservationIgnored private var nextVoice = 0
    @ObservationIgnored private let musicPlayer = AVAudioPlayerNode()
    @ObservationIgnored private var music: AVAudioPCMBuffer?
    @ObservationIgnored private var isReady = false

    private init() {
        isOn = !UserDefaults.standard.bool(forKey: "PDSoundOff")
    }

    /// Loads the sounds and starts the music; does nothing after the first call.
    func start() {
        guard !isReady else { return }
        isReady = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        try? AVAudioSession.sharedInstance().setActive(true)

        for effect in Effect.allCases { buffers[effect] = Self.load(effect.rawValue) }
        music = Self.load("music")
        guard let format = buffers[.move]?.format else { return }

        for _ in 0..<6 {
            let voice = AVAudioPlayerNode()
            engine.attach(voice)
            engine.connect(voice, to: engine.mainMixerNode, format: format)
            voices.append(voice)
        }
        engine.attach(musicPlayer)
        engine.connect(musicPlayer, to: engine.mainMixerNode, format: music?.format)
        musicPlayer.volume = 0.32
        // Interruptions, such as a call, stop the engine; start it again when they end.
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                               object: nil, queue: .main) { note in
            let ended = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                == AVAudioSession.InterruptionType.ended.rawValue
            if ended { MainActor.assumeIsolated { Sounds.shared.resume() } }
        }
        resume()
    }

    func play(_ effect: Effect) {
        guard isOn, isReady, let buffer = buffers[effect], !voices.isEmpty else { return }
        if !engine.isRunning { resume() }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.stop()
        voice.volume = effect.volume
        voice.scheduleBuffer(buffer)
        voice.play()
    }

    /// The effect for a step the courier has just taken, from the state it led to.
    func play(_ command: Command, result: SimState.Result) {
        if result == .blocked { return play(.blocked) }
        switch command {
        case .move: play(.move)
        case .turnLeft, .turnRight: play(.turn)
        case .pickUp: play(.pick)
        case .drop: play(.drop)
        case .useLever: play(.lever)
        case .loop, .endLoop, .stitch, .ifBridgeUp, .otherwise, .endIf, .whileClear, .endWhile: break
        }
    }

    private func resume() {
        guard isReady else { return }
        if !engine.isRunning { try? engine.start() }
        if isOn { startMusic() }
    }

    private func startMusic() {
        guard isReady, engine.isRunning, let music, !musicPlayer.isPlaying else { return }
        // A whole decoded buffer looped by the player node, so the loop has no gap.
        musicPlayer.scheduleBuffer(music, at: nil, options: .loops)
        musicPlayer.play()
    }

    private func stopMusic() {
        musicPlayer.stop()
    }

    private static func load(_ name: String) -> AVAudioPCMBuffer? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "m4a", subdirectory: "Sounds"),
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        try? file.read(into: buffer)
        return buffer
    }
}
#endif
