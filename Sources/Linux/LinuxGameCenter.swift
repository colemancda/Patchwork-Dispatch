#if !canImport(GameKit)
import Rules

/// Game Center on Linux, where there is none: the game's calls do nothing, and the HUD hides its achievements
/// button. Solved levels are still kept in the saved progress.
@MainActor
final class GameCenter {
    static let shared = GameCenter()

    /// Whether there is a Game Center to show: not on Linux.
    static let isAvailable = false

    private init() {}

    func start(solved: Set<Level.ID>) {}

    func solved(_ level: Level.ID) {}

    func showAchievements() {}
}
#endif
