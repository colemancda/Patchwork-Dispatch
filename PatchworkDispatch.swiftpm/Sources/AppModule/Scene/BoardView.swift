import SceneKit
import SwiftUI

/// Shows a game's board in an SCNView and ticks the game once per frame.
struct BoardView: UIViewRepresentable {
    let game: GameModel
    let board: BoardScene
    /// The rectangle, in this view's coordinates, the board should fill.
    let frame: CGRect

    func makeCoordinator() -> Coordinator {
        Coordinator(game: game, board: board)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = board.scene
        view.pointOfView = board.cameraNode
        view.backgroundColor = BoardScene.sky
        view.antialiasingMode = .multisampling4X
        view.isPlaying = true
        view.allowsCameraControl = false
        context.coordinator.start()
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.game = game
        board.frame(viewSize: view.bounds.size == .zero ? frame.size : view.bounds.size, board: frame)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SCNView, context: Context) -> CGSize? {
        nil
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator: NSObject {
        var game: GameModel
        let board: BoardScene
        private var link: CADisplayLink?
        private var last: CFTimeInterval?

        init(game: GameModel, board: BoardScene) {
            self.game = game
            self.board = board
        }

        func start() {
            let link = CADisplayLink(target: self, selector: #selector(frame(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        func stop() {
            link?.invalidate()
            link = nil
        }

        @objc private func frame(_ link: CADisplayLink) {
            let now = link.targetTimestamp
            // Cap a frame's time so a stall does not skip a step's animation.
            let seconds = min(last.map { now - $0 } ?? 0, 0.1)
            last = now
            game.tick(seconds)
            let shown = game.displayed
            board.show(from: shown.from, to: shown.to, progress: shown.progress)
        }
    }
}
