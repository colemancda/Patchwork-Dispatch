#if !canImport(AVFoundation)
import Foundation
import Observation
import Rules

/// The game's sound on Linux, with the iOS version's API and its on/off setting, kept in user defaults the same way.
/// It plays nothing yet: SDL3_mixer will play the effects and music.
@MainActor
@Observable
final class Sounds {
    static let shared = Sounds()

    enum Effect: String, CaseIterable {
        case move, turn, pick, drop, lever, blocked, won, place, remove, tap
    }

    var isOn: Bool {
        didSet {
            UserDefaults.standard.set(!isOn, forKey: "PDSoundOff")
            // Foundation on Linux keeps writes in memory until this, and loses them when the app quits.
            UserDefaults.standard.synchronize()
        }
    }

    private init() {
        isOn = !UserDefaults.standard.bool(forKey: "PDSoundOff")
    }

    func start() {}

    func play(_ effect: Effect) {}

    func play(_ command: Command, result: SimState.Result) {}
}
#endif
