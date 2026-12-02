import SwiftUI
import Rules

@main
struct PatchworkDispatchApp: App {
    var body: some Scene {
        WindowGroup {
            LevelSwitcher()
        }
    }
}

/// Shows one level at a time, starting where the player left off (Garden Workshop the first time),
/// and swaps in another when its link is tapped. Launch with `-PDLevel canal` (or another level's id)
/// to start elsewhere.
struct LevelSwitcher: View {
    @State private var progress = SavedProgress.shared

    var body: some View {
        GameView(level: .level(progress.level)) { progress.level = $0 }
            .id(progress.level)
            .task { @MainActor in
                Sounds.shared.start()
                GameCenter.shared.start(solved: progress.solved)
            }
    }
}
