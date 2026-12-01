import Rules
import SwiftUI

/// A level's screen: the board with the mission above it, and the program pad beside it, or below it
/// on a phone held upright.
struct GameView: View {
    @State private var game: GameModel
    @State private var board: BoardScene
    @State private var headerHeight: CGFloat = 0
    /// Opens another level.
    var choose: (Level.ID) -> Void = { _ in }

    private let progress = SavedProgress.shared

    init(level: Level, choose: @escaping (Level.ID) -> Void = { _ in }) {
        _game = State(initialValue: GameModel(level: level, program: SavedProgress.shared.program(for: level.id)))
        _board = State(initialValue: BoardScene(level: level))
        self.choose = choose
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let stacked = size.width <= 640 && size.height > size.width
            Group {
                if stacked {
                    VStack(spacing: 0) {
                        stage(compact: true, uprightPhone: true)
                        // Two queues need more room, as in the web build.
                        ProgramPad(game: game, compact: true)
                            .frame(height: game.level.hasRoutine ? max(318, size.height * 0.5) : max(252, size.height * 0.42))
                            .padding(.horizontal, 7)
                            .padding(.bottom, 8)
                    }
                } else {
                    HStack(spacing: 0) {
                        stage(compact: size.height <= 440)
                        ProgramPad(game: game, compact: size.height <= 440)
                            .frame(width: max(265, size.width * 0.34))
                            .padding(size.height <= 440 ? 4 : 8)
                    }
                }
            }
        }
        .background(Theme.sky.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        // Keep the player's own cards; the Solve button's are only shown. Any win counts, the
        // developers' Solve button's included, so it opens the next level.
        .onChange(of: game.program) {
            if !game.isShowingSolution { progress.save(game.program, for: game.level.id) }
        }
        .onChange(of: game.run.state.result) {
            if game.run.state.result == .won { progress.markSolved(game.level.id) }
        }
        #if DEBUG
        .task {
            // For checking playback without touch: launch with -PDSolve to play the solution.
            if ProcessInfo.processInfo.arguments.contains("-PDSolve") { game.solve() }
        }
        #endif
    }

    private func stage(compact: Bool, uprightPhone: Bool = false) -> some View {
        GeometryReader { proxy in
            // The board fills what the mission header leaves below it.
            let top = max(headerHeight, compact ? 64 : 78)
            let boardRect = CGRect(x: 10, y: top, width: max(0, proxy.size.width - 20),
                                   height: max(0, proxy.size.height - top - 9))
            ZStack(alignment: .topLeading) {
                BoardView(game: game, board: board, size: proxy.size, frame: boardRect, uprightPhone: uprightPhone)
                    .accessibilityHidden(true)
                MissionHeader(level: game.level, solved: progress.solved, compact: compact, choose: choose)
                    .padding(.top, compact ? 9 : 14)
                    .padding(.horizontal, compact ? 12 : 16)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .local).maxY } action: { headerHeight = $0 }
            }
        }
    }
}

/// The level's name, title and goal over the board, with links to the levels either side.
struct MissionHeader: View {
    let level: Level
    /// The levels the player has solved, ticked in the header and its links.
    var solved: Set<Level.ID> = []
    var compact = false
    var choose: (Level.ID) -> Void = { _ in }
    @State private var sounds = Sounds.shared
    @State private var showsCredits = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PATCHWORK DISPATCH · \(level.name.uppercased())")
                    .font(Theme.font(11, .semibold))
                    .tracking(1.3)
                    .foregroundStyle(Theme.mutedInk)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(level.title)
                        .font(Theme.font(compact ? 24 : 34, .black))
                        .tracking(-0.8)
                    if solved.contains(level.id) {
                        Label("Solved", systemImage: "checkmark.circle.fill")
                            .font(Theme.font(12, .heavy))
                            .foregroundStyle(Theme.link)
                    }
                }
                // On a phone the two-queue level needs the room for its board.
                if !(compact && level.hasRoutine) {
                    Text(level.goal)
                        .font(Theme.font(13, .semibold))
                        .lineLimit(compact ? 2 : 3)
                }
            }
            .accessibilityElement(children: .combine)
            links
        }
    }

    private var links: some View {
        let all = Level.all
        let index = all.firstIndex { $0.id == level.id } ?? 0
        return HStack(spacing: 12) {
            if index > 0 { link(all[index - 1], "← \(all[index - 1].name)") }
            if index < all.count - 1 {
                // The next level opens once this one is solved.
                if solved.contains(level.id) {
                    link(all[index + 1], "\(all[index + 1].name) →")
                } else {
                    Label(all[index + 1].name, systemImage: "lock.fill")
                        .labelStyle(TrailingIcon())
                        .font(Theme.font(12, .heavy))
                        .foregroundStyle(Theme.mutedInk.opacity(0.75))
                        .frame(minHeight: compact ? 32 : 44)
                        .accessibilityLabel("\(all[index + 1].name), locked until you solve this level")
                }
            }
            Spacer(minLength: 0)
            Button {
                sounds.isOn.toggle()
            } label: {
                Image(systemName: sounds.isOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .frame(minWidth: compact ? 32 : 44, minHeight: compact ? 32 : 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(sounds.isOn ? "Turn sound off" : "Turn sound on")
            Button("Credits") { showsCredits = true }
                .frame(minHeight: compact ? 32 : 44)
                .contentShape(Rectangle())
        }
        .font(Theme.font(12, .heavy))
        .foregroundStyle(Theme.link)
        .sheet(isPresented: $showsCredits) { CreditsView() }
    }

    private func link(_ other: Level, _ label: String) -> some View {
        Button(solved.contains(other.id) ? "\(label) ✓" : label) { choose(other.id) }
            .font(Theme.font(12, .heavy))
            .foregroundStyle(Theme.link)
            .frame(minHeight: compact ? 32 : 44)
            .contentShape(Rectangle())
            .accessibilityLabel("Open \(other.name)\(solved.contains(other.id) ? ", solved" : "")")
    }
}

/// A label with its icon after the title.
private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon.imageScale(.small)
        }
    }
}

/// Who made the game's sounds. Eric Matyas asks to be credited inside the game itself.
struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Music") {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\u{201C}Funky Gameplay\u{201D}")
                        Text("Music by Eric Matyas")
                        Link("www.soundimage.org", destination: URL(string: "https://soundimage.org")!)
                    }
                }
                Section("Sound effects") {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kenney (CC0)")
                        Link("www.kenney.nl", destination: URL(string: "https://www.kenney.nl")!)
                    }
                }
            }
            .navigationTitle("Credits")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
