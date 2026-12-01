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
    /// The steps the courier carries out, in order: loops repeated, Stitch cards replaced by the
    /// routine's cards, and an If card's cards kept only when the bridge ahead is raised at that
    /// point of the run, starting from `start` (the level's own start by default). Loop, If and their
    /// end cards take no step themselves.
    public func steps(for level: Level, from start: SimState? = nil) throws(ProgramProblem) -> [Step] {
        if let message = problem(for: level) { throw ProgramProblem(message: message) }
        var trace = Trace(level: level, state: start ?? SimState(level: level))
        let routine = level.hasRoutine ? Program.blocks(routine) : []
        trace.run(Program.blocks(main), routine: routine)
        return trace.steps
    }

    /// Why the program cannot run on `level`, or nil.
    public func problem(for level: Level) -> String? {
        if let message = Program.blockProblem(main) { return message }
        guard level.hasRoutine else { return nil }
        if let message = Program.blockProblem(routine) { return "Stitch routine: \(message)" }
        if routine.contains(.stitch) { return "A Stitch routine cannot call itself." }
        if main.contains(.stitch) && routine.isEmpty { return "Add cards to the Stitch routine first." }
        return nil
    }

    /// Checks that Loop and If cards each close, in order. An If may sit in a loop and a loop in an
    /// If, but neither inside one of its own kind.
    static func blockProblem(_ queue: [Command]) -> String? {
        var open: [Command] = []
        for command in queue {
            switch command {
            case .loop:
                if open.contains(where: \.isLoopCard) { return "Loops cannot sit inside other loops yet." }
                open.append(command)
            case .endLoop:
                guard open.contains(where: \.isLoopCard) else { return "End loop needs a Loop card before it." }
                guard open.last?.isLoopCard == true else { return "Close the If with End if before End loop." }
                open.removeLast()
            case .ifBridgeUp:
                if open.contains(.ifBridgeUp) { return "An If cannot sit inside another If." }
                open.append(command)
            case .endIf:
                guard open.contains(.ifBridgeUp) else { return "End if needs an If card before it." }
                guard open.last == .ifBridgeUp else { return "Close the loop with End loop before End if." }
                open.removeLast()
            default:
                break
            }
        }
        guard let last = open.last else { return nil }
        return last.isLoopCard ? "Every Loop needs an End loop after it." : "Every If needs an End if after it."
    }

    /// A queue's cards as nested blocks, each card paired with its index. Assumes `blockProblem`
    /// found nothing.
    indirect enum Block {
        case card(Command, Int)
        case loop(times: Int, [Block])
        case ifBridgeUp([Block])
    }

    static func blocks(_ queue: [Command]) -> [Block] {
        var stack: [(opener: Command?, blocks: [Block])] = [(nil, [])]
        for (index, command) in queue.enumerated() {
            switch command {
            case .loop, .ifBridgeUp:
                stack.append((command, []))
            case .endLoop, .endIf:
                let (opener, body) = stack.removeLast()
                if case .loop(let times) = opener {
                    stack[stack.count - 1].blocks.append(.loop(times: times, body))
                } else {
                    stack[stack.count - 1].blocks.append(.ifBridgeUp(body))
                }
            default:
                stack[stack.count - 1].blocks.append(.card(command, index))
            }
        }
        return stack[0].blocks
    }

    /// Walks the blocks, recording each step and playing it on the state so an If can look at the
    /// board as it will be. Once a step blocks or wins the state stops changing, but the steps still
    /// follow the cards, as the run never reaches them.
    private struct Trace {
        let level: Level
        var state: SimState
        var steps: [Step] = []

        mutating func run(_ blocks: [Block], routine: [Block], stitchCard: Int? = nil) {
            for block in blocks {
                switch block {
                case .card(let command, let index):
                    if command == .stitch && level.hasRoutine && stitchCard == nil {
                        run(routine, routine: [], stitchCard: index)
                    } else {
                        record(Step(command: command, card: stitchCard ?? index, routineCard: stitchCard == nil ? nil : index))
                    }
                case .loop(let times, let body):
                    for _ in 0..<times { run(body, routine: routine, stitchCard: stitchCard) }
                case .ifBridgeUp(let body):
                    if level.isBridgeUpAhead(in: state) { run(body, routine: routine, stitchCard: stitchCard) }
                }
            }
        }

        private mutating func record(_ step: Step) {
            steps.append(step)
            if state.result == .ready { state = level.execute(step.command, in: state) }
        }
    }
}
