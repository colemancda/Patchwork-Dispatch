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

/// Shows one level at a time, starting with Garden Workshop, and swaps in another when its link is
/// tapped. Launch with `-PDLevel canal` (or another level's id) to start elsewhere.
struct LevelSwitcher: View {
    @State private var level = UserDefaults.standard.string(forKey: "PDLevel").flatMap(Level.ID.init(rawValue:)) ?? .garden

    var body: some View {
        GameView(level: .level(level)) { level = $0 }
            .id(level)
    }
}
