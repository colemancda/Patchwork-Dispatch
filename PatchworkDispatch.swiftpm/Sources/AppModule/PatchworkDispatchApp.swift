import SwiftUI
import Rules

@main
struct PatchworkDispatchApp: App {
    var body: some Scene {
        WindowGroup {
            LevelList()
        }
    }
}

/// A stand-in until the board and program pad arrive: the levels and their goals.
struct LevelList: View {
    var body: some View {
        NavigationStack {
            List(Level.all) { level in
                VStack(alignment: .leading, spacing: 4) {
                    Text(level.name).font(.headline)
                    Text(level.goal).font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            .navigationTitle("Patchwork Dispatch")
        }
    }
}
