/// The player's cards: the main queue and, on a level that has one, the Stitch routine.
public struct Program: Hashable, Codable, Sendable {
    public var main: [Command]
    public var routine: [Command]

    public init(main: [Command] = [], routine: [Command] = []) {
        self.main = main
        self.routine = routine
    }
}

/// A program the courier cannot run, with the message the player sees.
public struct ProgramProblem: Error, Hashable, Sendable {
    public let message: String
}

/// One instruction the courier carries out, and the card it came from.
public struct Step: Hashable, Sendable {
    public let command: Command
    /// The main queue card that produced this step: the card itself, or the Stitch card that ran it.
    public let card: Int
    /// The routine card, when a Stitch card ran this step.
    public let routineCard: Int?
}

extension Program {
    /// The steps the courier carries out, in order: loops repeated and Stitch cards replaced by the
    /// routine's cards. Loop cards themselves take no step.
    public func steps(for level: Level) throws(ProgramProblem) -> [Step] {
        if let message = problem(for: level) { throw ProgramProblem(message: message) }
        let routineSteps = level.hasRoutine ? Program.unroll(routine) : []
        var steps: [Step] = []
        for (command, card) in Program.unroll(main) {
            if command == .stitch && level.hasRoutine {
                steps += routineSteps.map { Step(command: $0.command, card: card, routineCard: $0.card) }
            } else {
                steps.append(Step(command: command, card: card, routineCard: nil))
            }
        }
        return steps
    }

    /// Why the program cannot run on `level`, or nil.
    public func problem(for level: Level) -> String? {
        if let message = Program.loopProblem(main) { return message }
        guard level.hasRoutine else { return nil }
        if let message = Program.loopProblem(routine) { return "Stitch routine: \(message)" }
        if routine.contains(.stitch) { return "A Stitch routine cannot call itself." }
        if main.contains(.stitch) && routine.isEmpty { return "Add cards to the Stitch routine first." }
        return nil
    }

    static func loopProblem(_ queue: [Command]) -> String? {
        var open = false
        for command in queue {
            switch command {
            case .loop:
                if open { return "Loops cannot sit inside other loops yet." }
                open = true
            case .endLoop:
                if !open { return "End loop needs a Loop card before it." }
                open = false
            default:
                break
            }
        }
        return open ? "Every Loop needs an End loop after it." : nil
    }

    /// The queue's cards with each loop's body repeated, each paired with the card's index.
    static func unroll(_ queue: [Command]) -> [(command: Command, card: Int)] {
        var out: [(command: Command, card: Int)] = []
        var body: [(command: Command, card: Int)]? = nil
        var times = 0
        for (card, command) in queue.enumerated() {
            switch command {
            case .loop(let count):
                body = []
                times = count
            case .endLoop:
                if let body {
                    for _ in 0..<times { out += body }
                }
                body = nil
            default:
                if body != nil { body!.append((command, card)) } else { out.append((command, card)) }
            }
        }
        return out
    }
}
