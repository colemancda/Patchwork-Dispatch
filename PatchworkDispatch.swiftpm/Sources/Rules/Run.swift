/// A program being played on a level, one step at a time, as Run and Step do.
public struct Run: Sendable {
    public let level: Level
    public let program: Program
    /// The steps to carry out; empty when the program has a problem.
    public let steps: [Step]
    /// Why the program cannot run; shown when the player first runs or steps it.
    public let problem: String?
    public private(set) var state: SimState
    /// The index of the next step to carry out.
    public private(set) var next = 0
    /// The index of the step carried out last, for highlighting its card.
    public private(set) var current: Int?

    public static let endedMessage = "Program ended before delivery. Edit it or reset to try again."

    public init(level: Level, program: Program) {
        self.level = level
        self.program = program
        do {
            steps = try program.steps(for: level)
            problem = nil
        } catch {
            steps = []
            problem = error.message
        }
        state = SimState(level: level)
    }

    /// True once the courier has won, been blocked, or run out of steps.
    public var isFinished: Bool {
        state.result != .ready || (problem == nil && next >= steps.count)
    }

    /// The step to highlight: the one just carried out, or else the next one.
    public var highlighted: Step? {
        let index = current ?? next
        return steps.indices.contains(index) ? steps[index] : nil
    }

    /// Carries out the next step and returns the state before it, for animating the change.
    /// Returns nil, changing nothing, when the run is finished.
    @discardableResult
    public mutating func advance() -> SimState? {
        guard !isFinished else { return nil }
        let before = state
        if let problem {
            state = state.blocked(problem)
            return before
        }
        current = next
        state = level.execute(steps[next].command, in: state)
        next += 1
        if state.result == .ready && next == steps.count {
            state.message = Run.endedMessage
        }
        return before
    }

    /// Carries out every remaining step.
    public mutating func finish() {
        while advance() != nil {}
    }
}
