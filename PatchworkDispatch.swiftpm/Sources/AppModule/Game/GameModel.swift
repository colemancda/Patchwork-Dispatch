import Foundation
import Observation
import Rules

/// One level being played: the player's cards, the card being edited, and the run being watched.
/// Editing follows the web build: tapping a palette card adds it (or replaces the selected card),
/// and any edit resets the run while keeping the program.
@MainActor
@Observable
final class GameModel {
    enum Queue: Hashable {
        case main, routine
    }

    struct Selection: Hashable {
        var queue: Queue
        var index: Int
    }

    /// The step being animated: the state before it, and how long it takes.
    struct Animation {
        var from: SimState
        var duration: Double
    }

    let level: Level
    private(set) var program: Program
    private(set) var run: Run
    private(set) var selection: Selection?
    /// The queue new cards go into, on a level with a Stitch routine.
    private(set) var activeQueue: Queue = .main
    private(set) var isRunning = false
    private(set) var animation: Animation?
    /// Whether the cards are the level's solution, loaded by the Solve button and not edited since.
    private(set) var isShowingSolution = false
    /// A message that replaces the run's own until the next step.
    private var notice: String?
    /// The drawbridges the windmill has raised for this run, on Windmill Bridges. The Reset button
    /// raises a different set; editing the cards keeps it.
    private(set) var raised: Set<Point>
    /// Seconds per command, as the web build's tuning panel sets it.
    var stepSeconds = 0.32

    /// How far the current step's animation has got, kept out of observation so the HUD is not
    /// redrawn every frame.
    @ObservationIgnored private var elapsed = 0.0

    init(level: Level, program: Program = Program()) {
        self.level = level
        self.program = program
        let raised = Run.arrangements(of: level).randomElement() ?? []
        self.raised = raised
        run = Run(level: level, program: program, raised: raised)
        reset()
    }

    // MARK: - Reading

    func cards(_ queue: Queue) -> [Command] {
        queue == .main ? program.main : program.routine
    }

    func limit(_ queue: Queue) -> Int {
        queue == .main ? level.limit : level.routineLimit ?? 0
    }

    var isBusy: Bool { isRunning || animation != nil }

    var isEditing: Bool { selection != nil }

    var status: String {
        if let selection {
            return "Editing command \(selection.index + 1) · tap a command to replace it."
        }
        return notice ?? run.state.message
    }

    var statusResult: SimState.Result {
        isEditing ? .ready : run.state.result
    }

    /// The step whose card is highlighted: the one playing or the one that ended the run, else the next.
    private var highlightedStep: Step? {
        let index = (animation != nil || run.state.result != .ready) ? run.current : run.next
        guard let index, run.steps.indices.contains(index) else { return nil }
        return run.steps[index]
    }

    func isCurrent(_ queue: Queue, _ index: Int) -> Bool {
        guard let step = highlightedStep else { return false }
        return queue == .main ? step.card == index : step.routineCard == index
    }

    func isSelected(_ queue: Queue, _ index: Int) -> Bool {
        selection == Selection(queue: queue, index: index)
    }

    func canPlace(_ command: Command) -> Bool {
        guard !isBusy else { return false }
        let target = selection?.queue ?? activeQueue
        if command == .stitch && target == .routine { return false }
        return isEditing || cards(target).count < limit(target)
    }

    var canStep: Bool { !isBusy && !run.isFinished }
    var canRun: Bool { isRunning || (animation == nil && !run.isFinished) }
    var canMoveEarlier: Bool { (selection?.index ?? 0) > 0 }
    var canMoveLater: Bool {
        guard let selection else { return false }
        return selection.index < cards(selection.queue).count - 1
    }
    var canChangeRepeats: Bool {
        guard let selection, case .loop = cards(selection.queue)[selection.index] else { return false }
        return true
    }

    /// What the board shows this frame: the state before the step, the state after, and how far
    /// between them (0 to 1, not yet eased).
    var displayed: (from: SimState, to: SimState, progress: Double) {
        guard let animation else { return (run.state, run.state, 1) }
        return (animation.from, run.state, min(1, elapsed / max(animation.duration, 0.001)))
    }

    // MARK: - Editing

    func tapCard(_ queue: Queue, _ index: Int) {
        guard !isBusy else { return }
        Sounds.shared.play(.tap)
        selection = isSelected(queue, index) ? nil : Selection(queue: queue, index: index)
        activeQueue = queue
    }

    func chooseQueue(_ queue: Queue) {
        guard level.hasRoutine else { return }
        activeQueue = queue
        selection = nil
    }

    func place(_ command: Command) {
        guard canPlace(command) else { return }
        Sounds.shared.play(.place)
        if let selection {
            edit(selection.queue) { $0[selection.index] = command }
        } else {
            edit(activeQueue) { $0.append(command) }
        }
        reset()
    }

    func moveSelected(by offset: Int) {
        guard let selection else { return }
        let target = selection.index + offset
        guard cards(selection.queue).indices.contains(target) else { return }
        edit(selection.queue) { $0.swapAt(selection.index, target) }
        reset()
        self.selection = Selection(queue: selection.queue, index: target)
    }

    func cycleRepeats() {
        guard let selection, canChangeRepeats else { return }
        edit(selection.queue) { $0[selection.index] = $0[selection.index].withNextLoopCount }
        reset()
        self.selection = selection
    }

    func removeSelected() {
        guard let selection else { return }
        Sounds.shared.play(.remove)
        edit(selection.queue) { $0.remove(at: selection.index) }
        reset()
    }

    func finishEditing() {
        selection = nil
    }

    private func edit(_ queue: Queue, _ change: (inout [Command]) -> Void) {
        isShowingSolution = false
        switch queue {
        case .main: change(&program.main)
        case .routine: change(&program.routine)
        }
    }

    // MARK: - Playback

    /// Puts the courier back at the start, keeping the program.
    func reset() {
        isRunning = false
        animation = nil
        run = Run(level: level, program: program, raised: raised)
        selection = nil
        notice = program.main.isEmpty ? nil : "Ready from the first command."
    }

    /// The Reset button: puts the courier back and, on Windmill Bridges, has the windmill raise a
    /// different set of bridges.
    func restart() {
        let others = Run.arrangements(of: level).filter { $0 != raised }
        if let next = others.randomElement() { raised = next }
        reset()
        if !others.isEmpty { notice = "The windmill has set the bridges again. Ready from the first command." }
    }

    func step() {
        selection = nil
        advance()
    }

    func toggleRun() {
        guard canRun else { return }
        selection = nil
        isRunning.toggle()
        if isRunning && animation == nil { advance() }
    }

    /// Loads the level's solution and plays it.
    func solve() {
        program = level.solution
        isShowingSolution = true
        reset()
        isRunning = true
        advance()
    }

    private func advance() {
        guard let before = run.advance() else { return }
        // A program with a problem is blocked before it takes any step.
        if let index = run.current {
            Sounds.shared.play(run.steps[index].command, result: run.state.result)
        } else {
            Sounds.shared.play(.blocked)
        }
        notice = nil
        elapsed = 0
        animation = Animation(from: before, duration: stepSeconds)
    }

    /// Moves the animation on; called once per frame.
    func tick(_ seconds: Double) {
        guard let animation else {
            if isRunning { advance() }
            return
        }
        elapsed += seconds
        if elapsed >= animation.duration {
            self.animation = nil
            if run.isFinished { isRunning = false }
            // The fanfare waits for the courier to arrive.
            if run.state.result == .won && animation.from.result != .won { Sounds.shared.play(.won) }
        }
    }
}
