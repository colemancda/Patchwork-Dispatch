#if !canImport(UIKit)
import SceneKit
import SwiftUI

/// Shows a game's board and ticks the game once per frame, as the iOS `BoardView` does, under Cacao.
///
/// There's no UIKit here, so the `SCNView` is shown by `SceneSurface`. The display link's tick moves to the view's
/// delegate, and the gesture recognizers to `BoardControls`, fed by the surface's raw input. `BoardScene` is the
/// same on both.
struct BoardView: View {
    let game: GameModel
    let board: BoardScene
    /// The view's size, from its container.
    let size: CGSize
    /// The rectangle, in this view's coordinates, the board should fill.
    let frame: CGRect
    /// A phone held upright, which frames the 8×8 boards tighter.
    var uprightPhone = false

    @State private var coordinator: Coordinator

    init(game: GameModel, board: BoardScene, size: CGSize, frame: CGRect, uprightPhone: Bool = false) {
        self.game = game
        self.board = board
        self.size = size
        self.frame = frame
        self.uprightPhone = uprightPhone
        _coordinator = State(initialValue: Coordinator(game: game, board: board))
    }

    /// What framing depends on.
    private struct Framing: Equatable {
        var size: CGSize
        var frame: CGRect
        var uprightPhone: Bool
    }

    var body: some View {
        SceneSurface(view: coordinator.view) { input, _ in
            coordinator.handle(input)
        }
        .onChange(of: Framing(size: size, frame: frame, uprightPhone: uprightPhone), initial: true) { _, framing in
            coordinator.game = game
            board.frame(viewSize: framing.size, board: framing.frame, uprightPhone: framing.uprightPhone)
        }
        .onChange(of: ObjectIdentifier(game)) { _, _ in
            coordinator.game = game
        }
    }

    /// Owns the `SCNView`, ticks the game from its frame loop, and turns input into camera moves.
    @MainActor
    final class Coordinator: SCNSceneRendererDelegate {
        var game: GameModel
        let board: BoardScene
        let view = SCNView()
        private var controls = BoardControls()
        private var last: TimeInterval?

        init(game: GameModel, board: BoardScene) {
            self.game = game
            self.board = board
            view.scene = board.scene
            view.pointOfView = board.cameraNode
            view.backgroundColor = BoardScene.sky
            view.antialiasingMode = .multisampling4X
            view.isPlaying = true
            view.delegate = self
        }

        /// Each frame, before the scene moves on and is drawn: what the display link does on iOS. The frame loop
        /// runs on the main actor, from Cacao's loop.
        nonisolated func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
            MainActor.assumeIsolated { frame(at: time) }
        }

        private func frame(at now: TimeInterval) {
            // Cap a frame's time so a stall does not skip a step's animation.
            let seconds = min(last.map { now - $0 } ?? 0, 0.1)
            last = now
            game.tick(seconds)
            board.spin(by: seconds)
            let shown = game.displayed
            board.show(from: shown.from, to: shown.to, progress: shown.progress)
        }

        func handle(_ input: ExternalInput) {
            guard let event = Self.event(for: input) else { return }
            let commands = controls.handle(event, zoom: board.zoom, turn: board.turn, at: ProcessInfo.processInfo.systemUptime)
            for command in commands {
                switch command {
                case .hold:
                    board.holdView()
                case let .look(zoom, turn):
                    board.look(zoom: zoom, turn: turn)
                case let .settle(start, twist):
                    board.settleTurn(from: start, by: twist)
                case let .ease(zoom, turn):
                    board.ease(zoom: zoom, turn: turn)
                }
            }
        }

        /// The board's controls take the primary button, fingers, scrolls and keys going down.
        static func event(for input: ExternalInput) -> BoardControls.Event? {
            switch input {
            case let .pointer(phase, button, location):
                guard button == .primary else { return nil }
                return .press(Self.phase(phase), location)
            case let .touch(phase, finger, location):
                return .touch(Self.phase(phase), finger: finger, location)
            case let .scroll(x, y, _):
                return .scroll(x: x, y: y)
            case let .key(key):
                return key.isDown ? .key(usage: key.usage) : nil
            case .hover, .text, .focus:
                return nil
            }
        }

        private static func phase(_ phase: ExternalInput.Phase) -> BoardControls.Phase {
            switch phase {
            case .began: .began
            case .moved: .moved
            case .ended: .ended
            case .cancelled: .cancelled
            }
        }
    }
}
#endif
