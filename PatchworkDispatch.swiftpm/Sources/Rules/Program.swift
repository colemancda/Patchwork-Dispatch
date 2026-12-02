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
    /// routine's cards, an If card's cards kept only when the bridge ahead is raised at that point
    /// of the run (and its Else cards only when it is not), and a While card's repeated for as long
    /// as the way ahead is clear, starting from `start` (the level's own start by default). Loop,
    /// If, Else, While and their end cards take no step themselves.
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

    /// Checks that Loop, If and While cards each close, in order, and that an Else sits between an
    /// If and its End if. Each may sit inside the others, but not inside one of its own kind.
    static func blockProblem(_ queue: [Command]) -> String? {
        var open: [Command] = []
        for command in queue {
            switch command {
            case .loop:
                if open.contains(where: \.isLoopCard) { return "Loops cannot sit inside other loops yet." }
                open.append(command)
            case .endLoop:
                guard open.contains(where: \.isLoopCard) else { return "End loop needs a Loop card before it." }
                guard open.last?.isLoopCard == true else { return Program.closeFirst(open.last!, before: "End loop") }
                open.removeLast()
            case .ifBridgeUp:
                if open.contains(where: \.isIfCard) { return "An If cannot sit inside another If." }
                open.append(command)
            case .otherwise:
                // An open If becomes an open Else, so a second Else is caught.
                guard open.contains(where: \.isIfCard) else { return "Else needs an If card before it." }
                guard open.last?.isIfCard == true else { return Program.closeFirst(open.last!, before: "Else") }
                if open.last == .otherwise { return "An If can have only one Else." }
                open[open.count - 1] = .otherwise
            case .endIf:
                guard open.contains(where: \.isIfCard) else { return "End if needs an If card before it." }
                guard open.last?.isIfCard == true else { return Program.closeFirst(open.last!, before: "End if") }
                open.removeLast()
            case .whileClear:
                if open.contains(.whileClear) { return "A While cannot sit inside another While." }
                open.append(command)
            case .endWhile:
                guard open.contains(.whileClear) else { return "End while needs a While card before it." }
                guard open.last == .whileClear else { return Program.closeFirst(open.last!, before: "End while") }
                open.removeLast()
            default:
                break
            }
        }
        switch open.last {
        case nil: return nil
        case .whileClear: return "Every While needs an End while after it."
        case .ifBridgeUp, .otherwise: return "Every If needs an End if after it."
        default: return "Every Loop needs an End loop after it."
        }
    }

    private static func closeFirst(_ opener: Command, before end: String) -> String {
        switch opener {
        case .ifBridgeUp, .otherwise: "Close the If with End if before \(end)."
        case .whileClear: "Close the While with End while before \(end)."
        default: "Close the loop with End loop before \(end)."
        }
    }

    /// How many times one While card may repeat before the courier gives up, so a While whose
    /// cards never block the way cannot run for ever.
    public static let whileLimit = 40

    /// A queue's cards as nested blocks, each card paired with its index. Assumes `blockProblem`
    /// found nothing.
    indirect enum Block {
        case card(Command, Int)
        case loop(times: Int, [Block])
        case ifBridgeUp([Block], otherwise: [Block])
        case whileClear([Block])
    }

    static func blocks(_ queue: [Command]) -> [Block] {
        // Each open card with its cards so far; an If's cards move to `then` at its Else.
        var stack: [(opener: Command?, then: [Block]?, blocks: [Block])] = [(nil, nil, [])]
        for (index, command) in queue.enumerated() {
            switch command {
            case .loop, .ifBridgeUp, .whileClear:
                stack.append((command, nil, []))
            case .otherwise:
                stack[stack.count - 1].then = stack[stack.count - 1].blocks
                stack[stack.count - 1].blocks = []
            case .endLoop, .endIf, .endWhile:
                let (opener, then, body) = stack.removeLast()
                let block: Block = switch opener {
                case .loop(let times): .loop(times: times, body)
                case .whileClear: .whileClear(body)
                default: then.map { .ifBridgeUp($0, otherwise: body) } ?? .ifBridgeUp(body, otherwise: [])
                }
                stack[stack.count - 1].blocks.append(block)
            default:
                stack[stack.count - 1].blocks.append(.card(command, index))
            }
        }
        return stack[0].blocks
    }

    /// Walks the blocks, recording each step and playing it on the state so an If or While can look
    /// at the board as it will be. Once a step blocks or wins the state stops changing and If, Else
    /// and While cards stop running their cards; the rest of the steps still follow the cards, though the
    /// run never reaches them.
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
                case .ifBridgeUp(let then, let otherwise):
                    guard isPlaying else { break }
                    run(level.isBridgeUpAhead(in: state) ? then : otherwise, routine: routine, stitchCard: stitchCard)
                case .whileClear(let body):
                    var count = 0
                    while isPlaying && count < Program.whileLimit && level.isPathClear(in: state) {
                        run(body, routine: routine, stitchCard: stitchCard)
                        count += 1
                    }
                }
            }
        }

        private var isPlaying: Bool { state.result == .ready }

        private mutating func record(_ step: Step) {
            steps.append(step)
            if state.result == .ready { state = level.execute(step.command, in: state) }
        }
    }
}
