/// Everything that changes while a program runs.
public struct SimState: Hashable, Codable, Sendable {
    public enum Load: String, Codable, Sendable {
        /// The power cell is on its starting tile.
        case waiting
        /// The courier carries it.
        case carried
        /// It sits in the socket.
        case delivered
    }

    public enum Result: String, Codable, Sendable {
        case ready, blocked, won
    }

    public var position: Point
    /// Quarter turns clockwise from north, counted without wrapping, so a turn always animates the
    /// short way round: a left turn subtracts one, a right turn adds one.
    public var heading: Int
    public var load: Load
    public var result: Result
    public var message: String
    /// Canal Crossing's drawbridge.
    public var bridgeDown: Bool
    /// Windmill Bridges' drawbridges that are up.
    public var raised: Set<Point>
    /// Crate Quay's crates, in the level's order; nil once a crate has sunk into the water.
    public var crates: [Point?]
    /// Water tiles a sunken crate has filled.
    public var filled: Set<Point>

    public var facing: Direction { Direction(quarterTurns: heading) }

    /// The state at the start of a run. On Windmill Bridges and Twin Bridges `raised` says which
    /// drawbridges the windmill has raised; by default all it can raise at once.
    public init(level: Level, raised: Set<Point>? = nil) {
        position = level.start
        heading = level.facing.rawValue
        load = .waiting
        result = .ready
        message = "Tap a command to add it."
        bridgeDown = false
        self.raised = raised ?? level.mostRaised
        crates = level.crates
        filled = []
    }

    func blocked(_ message: String) -> SimState {
        var state = self
        state.result = .blocked
        state.message = message
        return state
    }
}

extension Level {
    /// The state after the courier carries out `command`. A command that cannot be carried out
    /// leaves the board as it was and blocks, with the reason as the message.
    public func execute(_ command: Command, in state: SimState) -> SimState {
        var next = state
        next.result = .ready
        next.message = "Instruction complete."
        switch command {
        case .move:
            let to = next.position + next.facing
            if id == .crates {
                if let problem = push(&next, to: to) { return next.blocked(problem) }
            } else if let problem = moveProblem(from: next.position, to: to, bridgeDown: next.bridgeDown, raised: next.raised) {
                return next.blocked(problem)
            }
            next.position = to
        case .turnLeft:
            next.heading -= 1
        case .turnRight:
            next.heading += 1
        case .useLever where !bridgeLevers.isEmpty:
            guard let bridge = bridgeLevers[next.position] else { return next.blocked("Stand on a lever tile to use it.") }
            if next.raised.remove(bridge) != nil {
                next.message = "Bridge lowered."
            } else {
                next.raised.insert(bridge)
                next.message = "Bridge raised. It was already down!"
            }
        case .useLever:
            guard let lever, next.position == lever else { return next.blocked("Stand on the lever tile to use it.") }
            next.bridgeDown = true
            next.message = "Drawbridge lowered."
        case .pickUp:
            guard next.load == .waiting, next.position == cell else {
                return next.blocked("Stand on the power cell to pick it up.")
            }
            next.load = .carried
            next.message = "Power cell picked up."
        case .drop:
            guard next.load == .carried else { return next.blocked("Pick up the power cell first.") }
            guard next.position == socket else { return next.blocked("Stand on the teal socket to deliver the cell.") }
            next.load = .delivered
            next.result = .won
            next.message = "Delivery complete!"
        case .loop, .endLoop, .stitch, .ifBridgeUp, .otherwise, .endIf, .whileClear, .endWhile:
            // Program.steps(for:) expands these; on a level without a routine a Stitch card is unknown.
            return next.blocked("Unknown command.")
        }
        return next
    }

    /// Crate Quay: checks the step to `to` and pushes a crate standing there one tile further,
    /// sinking it if that tile is open water. Returns why the step is impossible, or nil.
    private func push(_ state: inout SimState, to: Point) -> String? {
        guard let tile = tile(at: to) else { return "That move would go off the board." }
        if tile == "#" { return "A hedge blocks the way." }
        if tile == "~" && !state.filled.contains(to) { return "The water blocks the way. Push a crate into it." }
        // The step is otherwise possible, but the courier keeps to its walkways.
        let walkway = isWalkway(to, filled: state.filled)
        guard let index = state.crates.firstIndex(where: { $0 == to }) else { return walkway ? nil : Level.offPath }
        let target = to + state.facing
        guard let targetTile = self.tile(at: target) else { return "The crate cannot be pushed off the board." }
        if targetTile == "#" { return "A hedge stops the crate." }
        if state.crates.contains(where: { $0 == target }) { return "Another crate stops it." }
        if target == cell || target == socket { return "Keep the crate off the cell and the socket." }
        guard walkway else { return Level.offPath }
        if targetTile == "~" && !state.filled.contains(target) {
            state.crates[index] = nil
            state.filled.insert(target)
            state.message = "The crate fills the water!"
        } else {
            state.crates[index] = target
        }
        return nil
    }
}
