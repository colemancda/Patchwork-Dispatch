#if canImport(GameKit)
import GameKit
import Rules
import UIKit

/// Game Center: signs the player in at launch and awards one achievement for each level solved.
/// The achievements are set up in App Store Connect with the identifiers `achievementID(for:)` gives.
/// Without a signed-in player nothing is reported; once one signs in, levels already solved on this
/// device are reported then, so none are lost.
@MainActor
final class GameCenter {
    static let shared = GameCenter()

    /// Whether there is a Game Center to show: not on Linux.
    static let isAvailable = true

    /// Levels solved that Game Center has not yet been told about.
    private var pending: Set<Level.ID> = []
    private var isStarted = false

    private init() {}

    /// The achievement for solving `level`, as App Store Connect knows it.
    static func achievementID(for level: Level.ID) -> String {
        "com.colemancda.PatchworkDispatch.solved.\(level.rawValue)"
    }

    /// Signs the player in, showing Game Center's sign-in sheet if it asks to, and then reports
    /// `solved`. Does nothing after the first call.
    func start(solved: Set<Level.ID>) {
        guard !isStarted else { return }
        isStarted = true
        pending.formUnion(solved)
        GKLocalPlayer.local.authenticateHandler = { viewController, _ in
            MainActor.assumeIsolated {
                if let viewController {
                    GameCenter.presenter?.present(viewController, animated: true)
                } else {
                    GameCenter.shared.flush()
                }
            }
        }
    }

    /// Awards the achievement for `level`, now if the player is signed in, else once they are.
    func solved(_ level: Level.ID) {
        pending.insert(level)
        flush()
    }

    /// Opens Game Center's achievements.
    func showAchievements() {
        GKAccessPoint.shared.trigger(state: .achievements) {}
    }

    private func flush() {
        guard GKLocalPlayer.local.isAuthenticated, !pending.isEmpty else { return }
        let achievements = pending.map { level in
            let achievement = GKAchievement(identifier: GameCenter.achievementID(for: level))
            achievement.percentComplete = 100
            achievement.showsCompletionBanner = true
            return achievement
        }
        let reported = pending
        pending = []
        GKAchievement.report(achievements) { error in
            // Try again at the next win if Game Center could not be reached.
            if error != nil { MainActor.assumeIsolated { GameCenter.shared.pending.formUnion(reported) } }
        }
    }

    /// The view controller to show the sign-in sheet over.
    private static var presenter: UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
#endif
