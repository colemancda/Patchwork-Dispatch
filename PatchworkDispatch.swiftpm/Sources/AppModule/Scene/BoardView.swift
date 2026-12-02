#if canImport(UIKit)
// Linux has its own, on Cacao: Sources/Linux/LinuxBoardView.swift at the repository's root.
import SceneKit
import SwiftUI

/// Shows a game's board in an SCNView and ticks the game once per frame.
struct BoardView: UIViewRepresentable {
    let game: GameModel
    let board: BoardScene
    /// The view's size, from its container: the SCNView's own bounds are still zero on the first
    /// update, which would frame the board for the wrong size.
    let size: CGSize
    /// The rectangle, in this view's coordinates, the board should fill.
    let frame: CGRect
    /// A phone held upright, which frames the 8×8 boards tighter.
    var uprightPhone = false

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
        // Pinch zooms; a one-finger drag sideways or a two-finger twist turns the board; a double tap
        // puts the view back. There is deliberately no panning.
        view.allowsCameraControl = false
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinched(_:)))
        let twist = UIRotationGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.twisted(_:)))
        let reset = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        reset.numberOfTapsRequired = 2
        let drag = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.dragged(_:)))
        drag.maximumNumberOfTouches = 1
        for recognizer in [pinch, twist, reset, drag] as [UIGestureRecognizer] {
            recognizer.delegate = context.coordinator
            view.addGestureRecognizer(recognizer)
        }
        context.coordinator.start()
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.game = game
        board.frame(viewSize: size, board: frame,
                    uprightPhone: uprightPhone)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SCNView, context: Context) -> CGSize? {
        nil
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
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

        private var startZoom = 1.0
        private var startTurn: Float = 0

        @objc func pinched(_ pinch: UIPinchGestureRecognizer) {
            if pinch.state == .began { board.holdView(); startZoom = board.zoom }
            board.look(zoom: startZoom * pinch.scale, turn: board.turn)
        }

        @objc func twisted(_ twist: UIRotationGestureRecognizer) {
            if twist.state == .began { board.holdView(); startTurn = board.turn }
            // Twisting clockwise turns the board clockwise, so the camera circles the other way.
            // The board follows the fingers, then settles on a quarter turn when they let go.
            switch twist.state {
            case .ended, .cancelled, .failed:
                board.settleTurn(from: startTurn, by: Float(twist.rotation))
            default:
                board.look(zoom: board.zoom, turn: startTurn + Float(twist.rotation))
            }
        }

        /// How far a finger drags sideways to turn the board a quarter.
        private let pointsPerQuarter: CGFloat = 180

        @objc func dragged(_ drag: UIPanGestureRecognizer) {
            if drag.state == .began { board.holdView(); startTurn = board.turn }
            let view = drag.view
            // Dragging right carries the board's front to the right, so the camera circles the other way.
            let angle = { (dx: CGFloat) in -Float(dx / self.pointsPerQuarter) * .pi / 2 }
            switch drag.state {
            case .ended, .cancelled, .failed:
                // A flick carries on a little, so a quick swipe turns the board even when short.
                let flung = drag.translation(in: view).x + drag.velocity(in: view).x * 0.12
                board.settleTurn(from: startTurn, by: angle(flung))
            default:
                board.look(zoom: board.zoom, turn: startTurn + angle(drag.translation(in: view).x))
            }
        }

        @objc func doubleTapped(_ tap: UITapGestureRecognizer) {
            // Back to the fitted view, by the shorter way round.
            let lap = 2 * Float.pi
            board.ease(zoom: 1, turn: (board.turn / lap).rounded() * lap)
        }

        // Pinch and twist together, as in Maps.
        nonisolated func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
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
            board.spin(by: seconds)
            let shown = game.displayed
            board.show(from: shown.from, to: shown.to, progress: shown.progress)
        }
    }
}
#endif
