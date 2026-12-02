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
    public static let luckyMessage = "Delivered, but only because of how these bridges stood. Make it work however the windmill sets them."

    /// Whether a delivery must also win with every other arrangement of the drawbridges, so the
    /// level is solved by a program and not by luck.
    private let checksEveryArrangement: Bool

    /// A run from the level's start. On Windmill Bridges and Twin Bridges `raised` is the
    /// drawbridges the windmill has raised for this run; by default all it can raise at once.
    public init(level: Level, program: Program, raised: Set<Point>? = nil) {
        self.init(level: level, program: program, raised: raised, checksEveryArrangement: !level.bridges.isEmpty)
    }

    private init(level: Level, program: Program, raised: Set<Point>?, checksEveryArrangement: Bool) {
        self.level = level
        self.program = program
        self.checksEveryArrangement = checksEveryArrangement
        let start = SimState(level: level, raised: raised)
        do {
            steps = try program.steps(for: level, from: start)
            problem = nil
        } catch {
            steps = []
            problem = error.message
        }
        state = start
    }

    /// Every set of the level's drawbridges the windmill can raise: any of a lever's bridges, and
    /// one of each pair.
    public static func arrangements(of level: Level) -> [Set<Point>] {
        if !level.bridgePairs.isEmpty {
            return level.bridgePairs.reduce([Set<Point>()]) { sets, pair in
                sets.flatMap { set in pair.map { set.union([$0]) } }
            }
        }
        let bridges = level.bridges.sorted { ($0.z, $0.x) < ($1.z, $1.x) }
        return (0..<(1 << bridges.count)).map { mask in
            Set(bridges.indices.filter { mask & (1 << $0) != 0 }.map { bridges[$0] })
        }
    }

    /// Whether the program delivers the cell whichever drawbridges start raised.
    public func winsEveryArrangement() -> Bool {
        Run.arrangements(of: level).allSatisfy { raised in
            var run = Run(level: level, program: program, raised: raised, checksEveryArrangement: false)
            run.finish()
            return run.state.result == .won
        }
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
        if state.result == .won && checksEveryArrangement && !winsEveryArrangement() {
            state.result = .blocked
            state.message = Run.luckyMessage
        }
        return before
    }

    /// Carries out every remaining step.
    public mutating func finish() {
        while advance() != nil {}
    }
}
