import Foundation
import Observation
import Rules

/// What the player has done, kept in the app's user defaults so it is there next launch: the level
/// they were on, the cards they laid on each level, and the levels they have solved.
@MainActor
@Observable
final class SavedProgress {
    static let shared = SavedProgress(defaults: .standard)

    /// The level last open. Launching with `-PDLevel <id>` starts there instead, for a single launch.
    var level: Level.ID {
        didSet { defaults.set(level.rawValue, forKey: Keys.level); persist() }
    }

    /// Levels won, which opens the level after each.
    private(set) var solved: Set<Level.ID>

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        level = defaults.string(forKey: Keys.level).flatMap(Level.ID.init(rawValue:)) ?? .garden
        solved = Set((defaults.stringArray(forKey: Keys.solved) ?? []).compactMap(Level.ID.init(rawValue:)))
    }

    /// The cards last laid on `level`, or none.
    func program(for level: Level.ID) -> Program {
        guard let data = defaults.data(forKey: Keys.program(level)),
              let program = try? JSONDecoder().decode(Program.self, from: data) else { return Program() }
        return program
    }

    func save(_ program: Program, for level: Level.ID) {
        if program == Program() {
            defaults.removeObject(forKey: Keys.program(level))
        } else if let data = try? JSONEncoder().encode(program) {
            defaults.set(data, forKey: Keys.program(level))
        }
        persist()
    }

    /// Records a first win, and awards its Game Center achievement.
    func markSolved(_ level: Level.ID) {
        guard !solved.contains(level) else { return }
        GameCenter.shared.solved(level)
        solved.insert(level)
        defaults.set(Level.all.map(\.id).filter(solved.contains).map(\.rawValue), forKey: Keys.solved)
        persist()
    }

    /// Writes the defaults to disk. Apple's platforms do that on their own; Foundation elsewhere keeps writes in
    /// memory until `synchronize()`, and loses them when the app quits.
    private func persist() {
        #if !canImport(Darwin)
        defaults.synchronize()
        #endif
    }

    private enum Keys {
        static let level = "PDLevel"
        static let solved = "PDSolved"
        static func program(_ level: Level.ID) -> String { "PDProgram.\(level.rawValue)" }
    }
}
