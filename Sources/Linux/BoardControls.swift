import Foundation

/// Turns mouse, touch, scroll and key input over the board into camera moves, as the iOS board's gesture
/// recognizers do: a drag sideways turns the board and settles on a quarter turn, a flick carries on, two fingers
/// pinch to zoom and twist to turn, a double click or tap puts the view back, and the wheel zooms.
///
/// It knows nothing of the UI toolkit or the scene: the view passes it events and the board's zoom and turn, and
/// carries out the commands it returns on `BoardScene`.
struct BoardControls {

    enum Phase: Equatable {
        case began
        case moved
        case ended
        case cancelled
    }

    enum Event {
        /// The primary mouse button, pressed, dragged and released, at a point in the view.
        case press(Phase, CGPoint)
        /// A finger on a touch screen.
        case touch(Phase, finger: UInt64, CGPoint)
        /// A wheel or trackpad scroll; positive `y` scrolls away from the user.
        case scroll(x: Double, y: Double)
        /// A key pressed, by its USB HID keyboard usage.
        case key(usage: UInt32)
    }

    /// What `BoardScene` should do: `holdView()`, `look(zoom:turn:)`, `settleTurn(from:by:)` or `ease(zoom:turn:)`.
    enum Command: Equatable {
        case hold
        case look(zoom: Double, turn: Float)
        case settle(from: Float, by: Float)
        case ease(zoom: Double, turn: Float)
    }

    /// How far a drag goes sideways to turn the board a quarter, as on iOS.
    static let pointsPerQuarter: CGFloat = 180

    /// How long a flick carries on, in seconds of its speed, as on iOS.
    static let flickCarry: CGFloat = 0.12

    /// How soon, and how near, a second press makes a double click.
    static let doubleClickTime: TimeInterval = 0.3
    static let doubleClickDistance: CGFloat = 10

    /// How much one notch of the wheel zooms.
    static let wheelZoom = 1.1

    /// How much a key press zooms.
    static let keyZoom = 1.25

    /// A drag that turns the board: where it started, the turn then, and its recent moves, to measure a flick.
    private struct Drag {
        var start: CGPoint
        var startTurn: Float
        var samples: [(time: TimeInterval, x: CGFloat)]
        /// The second press of a double click, which only puts the view back.
        var isDoubleClick: Bool
    }

    /// Two fingers pinching and twisting: the zoom and turn when the second came down, and their distance and angle.
    private struct Pinch {
        var startZoom: Double
        var startTurn: Float
        var distance: CGFloat
        var angle: CGFloat
        var twist: Float = 0
    }

    private var drag: Drag?
    private var pinch: Pinch?
    private var fingers: [UInt64: CGPoint] = [:]
    /// The finger dragging, when one finger turns the board.
    private var dragFinger: UInt64?
    /// After a pinch, the fingers left down do nothing until all are lifted.
    private var waitsForLift = false
    private var lastPress: (time: TimeInterval, location: CGPoint)?

    /// The commands for an event, given the board's zoom and turn now, at a time in seconds.
    mutating func handle(_ event: Event, zoom: Double, turn: Float, at time: TimeInterval) -> [Command] {
        switch event {
        case let .press(phase, location):
            return dragged(phase, at: location, zoom: zoom, turn: turn, time: time)
        case let .touch(phase, finger, location):
            return touched(phase, finger: finger, at: location, zoom: zoom, turn: turn, time: time)
        case let .scroll(_, y):
            guard y != 0 else { return [] }
            return [.hold, .look(zoom: zoom * Foundation.pow(Self.wheelZoom, y), turn: turn)]
        case let .key(usage):
            return pressed(usage, zoom: zoom, turn: turn)
        }
    }

    // MARK: Dragging

    /// The turn for a drag `dx` points to the right: dragging right carries the board's front to the right, so the
    /// camera circles the other way.
    static func angle(_ dx: CGFloat) -> Float {
        -Float(dx / pointsPerQuarter) * .pi / 2
    }

    private mutating func dragged(_ phase: Phase, at location: CGPoint, zoom: Double, turn: Float, time: TimeInterval) -> [Command] {
        switch phase {
        case .began:
            if let last = lastPress, time - last.time <= Self.doubleClickTime,
               hypot(location.x - last.location.x, location.y - last.location.y) <= Self.doubleClickDistance {
                lastPress = nil
                drag = Drag(start: location, startTurn: turn, samples: [], isDoubleClick: true)
                // Back to the fitted view, by the shorter way round.
                let lap = 2 * Float.pi
                return [.ease(zoom: 1, turn: (turn / lap).rounded() * lap)]
            }
            lastPress = (time, location)
            drag = Drag(start: location, startTurn: turn, samples: [(time, location.x)], isDoubleClick: false)
            return [.hold]
        case .moved:
            guard var current = drag, !current.isDoubleClick else { return [] }
            current.samples.append((time, location.x))
            current.samples.removeAll { time - $0.time > 0.1 }
            drag = current
            return [.look(zoom: zoom, turn: current.startTurn + Self.angle(location.x - current.start.x))]
        case .ended, .cancelled:
            guard let current = drag else { return [] }
            drag = nil
            guard !current.isDoubleClick else { return [] }
            // A flick carries on a little, so a quick swipe turns the board even when short.
            var flung = location.x - current.start.x
            if phase == .ended, let first = current.samples.first, let last = current.samples.last, last.time > first.time {
                flung += (last.x - first.x) / CGFloat(last.time - first.time) * Self.flickCarry
            }
            return [.settle(from: current.startTurn, by: Self.angle(flung))]
        }
    }

    // MARK: Touches

    private mutating func touched(
        _ phase: Phase, finger: UInt64, at location: CGPoint, zoom: Double, turn: Float, time: TimeInterval
    ) -> [Command] {
        switch phase {
        case .began:
            fingers[finger] = location
            if waitsForLift { return [] }
            if fingers.count == 2 {
                // A second finger: the drag becomes a pinch and twist, from where the board is now.
                drag = nil
                dragFinger = nil
                let (distance, angle) = spread()
                pinch = Pinch(startZoom: zoom, startTurn: turn, distance: distance, angle: angle)
                return [.hold]
            }
            guard fingers.count == 1 else { return [] }
            dragFinger = finger
            return dragged(.began, at: location, zoom: zoom, turn: turn, time: time)
        case .moved:
            guard fingers[finger] != nil else { return [] }
            fingers[finger] = location
            if var current = pinch, fingers.count >= 2 {
                let (distance, angle) = spread()
                guard current.distance > 0 else { return [] }
                // Twisting clockwise turns the board clockwise, so the camera circles the other way, as on iOS.
                // The shorter way round, across the angle's jump at ±π.
                var twist = angle - current.angle
                if twist > .pi { twist -= 2 * .pi } else if twist < -.pi { twist += 2 * .pi }
                current.twist = Float(twist)
                pinch = current
                return [.look(zoom: current.startZoom * Double(distance / current.distance), turn: current.startTurn + current.twist)]
            }
            guard finger == dragFinger else { return [] }
            return dragged(.moved, at: location, zoom: zoom, turn: turn, time: time)
        case .ended, .cancelled:
            fingers[finger] = nil
            defer { if fingers.isEmpty { waitsForLift = false } }
            if let current = pinch {
                pinch = nil
                waitsForLift = !fingers.isEmpty
                return [.settle(from: current.startTurn, by: current.twist)]
            }
            guard finger == dragFinger else { return [] }
            dragFinger = nil
            return dragged(phase, at: location, zoom: zoom, turn: turn, time: time)
        }
    }

    /// The distance between the first two fingers, and the angle from the first to the second, clockwise on screen.
    private func spread() -> (CGFloat, CGFloat) {
        let points = fingers.sorted { $0.key < $1.key }.prefix(2).map(\.value)
        guard points.count == 2 else { return (0, 0) }
        let dx = points[1].x - points[0].x
        let dy = points[1].y - points[0].y
        return (hypot(dx, dy), atan2(dy, dx))
    }

    // MARK: Keys

    /// USB HID keyboard usages.
    enum Usage {
        static let escape: UInt32 = 0x29
        static let home: UInt32 = 0x4A
        static let right: UInt32 = 0x4F
        static let left: UInt32 = 0x50
        static let down: UInt32 = 0x51
        static let up: UInt32 = 0x52
        static let minus: UInt32 = 0x2D
        static let equals: UInt32 = 0x2E
    }

    private func pressed(_ usage: UInt32, zoom: Double, turn: Float) -> [Command] {
        let quarter = Float.pi / 2
        switch usage {
        case Usage.left:
            return [.settle(from: turn, by: quarter)]
        case Usage.right:
            return [.settle(from: turn, by: -quarter)]
        case Usage.up, Usage.equals:
            return [.ease(zoom: zoom * Self.keyZoom, turn: turn)]
        case Usage.down, Usage.minus:
            return [.ease(zoom: zoom / Self.keyZoom, turn: turn)]
        case Usage.escape, Usage.home:
            let lap = 2 * Float.pi
            return [.ease(zoom: 1, turn: (turn / lap).rounded() * lap)]
        default:
            return []
        }
    }
}
