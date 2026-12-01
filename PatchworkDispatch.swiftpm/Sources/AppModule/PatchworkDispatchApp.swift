import SwiftUI
import Rules

@main
struct PatchworkDispatchApp: App {
    var body: some Scene {
        WindowGroup {
            GameView(level: .garden)
        }
    }
}
