import Rules
import SwiftUI

/// A level's screen: the board with the mission above it, and the program pad beside it, or below it
/// on a phone held upright.
struct GameView: View {
    @State private var game: GameModel
    @State private var board: BoardScene

    init(level: Level) {
        _game = State(initialValue: GameModel(level: level))
        _board = State(initialValue: BoardScene(level: level))
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let stacked = size.width <= 640 && size.height > size.width
            Group {
                if stacked {
                    VStack(spacing: 0) {
                        stage(compact: true)
                        ProgramPad(game: game, compact: true)
                            .frame(height: max(252, size.height * 0.42))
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
        .task {
            // For checking playback without touch: launch with -PDSolve to play the solution.
            if ProcessInfo.processInfo.arguments.contains("-PDSolve") { game.solve() }
        }
    }

    private func stage(compact: Bool) -> some View {
        GeometryReader { proxy in
            let headerHeight: CGFloat = compact ? 70 : 110
            let boardRect = CGRect(x: 10, y: headerHeight, width: max(0, proxy.size.width - 20),
                                   height: max(0, proxy.size.height - headerHeight - 9))
            ZStack(alignment: .topLeading) {
                BoardView(game: game, board: board, frame: boardRect)
                    .accessibilityHidden(true)
                MissionHeader(level: game.level, compact: compact)
                    .padding(.top, compact ? 9 : 14)
                    .padding(.horizontal, compact ? 12 : 16)
            }
        }
    }
}

/// The level's name, title and goal over the board.
struct MissionHeader: View {
    let level: Level
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("PATCHWORK DISPATCH · \(level.name.uppercased())")
                .font(Theme.font(11, .semibold))
                .tracking(1.3)
                .foregroundStyle(Theme.mutedInk)
            Text(level.title)
                .font(Theme.font(compact ? 24 : 34, .black))
                .tracking(-0.8)
            Text(level.goal)
                .font(Theme.font(13, .semibold))
                .lineLimit(compact ? 2 : 3)
        }
        .accessibilityElement(children: .combine)
    }
}
