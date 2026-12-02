import Testing
@testable import Rules

@Suite("Levels")
struct LevelTests {
    @Test("Each level's solution delivers the cell", arguments: Level.all)
    func solutionWins(_ level: Level) throws {
        var run = Run(level: level, program: level.solution)
        #expect(run.problem == nil)
        run.finish()
        #expect(run.state.result == .won)
        #expect(run.state.message == "Delivery complete!")
        #expect(run.state.load == .delivered)
        #expect(run.state.position == level.socket)
    }

    @Test("Each solution fits the level's queues", arguments: Level.all)
    func solutionFits(_ level: Level) {
        #expect(level.solution.main.count <= level.limit)
        #expect(level.solution.routine.count <= (level.routineLimit ?? 0))
        let offered = Set(level.palette.map(\.paletteLabel))
        for command in level.solution.main + level.solution.routine {
            #expect(offered.contains(command.paletteLabel), "\(command) is not in \(level.name)'s palette")
        }
    }

    @Test("Boards are rectangular", arguments: Level.all)
    func rectangular(_ level: Level) {
        #expect(level.rows.allSatisfy { $0.count == level.width })
    }

    @Test("Heights follow the terrain")
    func heights() {
        #expect(Level.canal.height(at: Point(0, 0)) == 1.1)
        #expect(Level.canal.height(at: Point(4, 1)) == 0.55)
        #expect(Level.canal.height(at: Point(0, 4)) == 0)
        let terraces = Level.terraces
        #expect(terraces.height(at: Point(7, 7)) == 0)
        #expect(terraces.height(at: Point(1, 1)) == 3 * Level.terraceRise)
        #expect(terraces.stair(at: Point(5, 5)) == Level.Stair(rises: .north, low: 0))
        #expect(terraces.height(at: Point(5, 5)) == Level.terraceRise / 2)
        #expect(terraces.stair(at: Point(3, 5)) == Level.Stair(rises: .west, low: 1))
        #expect(terraces.stair(at: Point(1, 3)) == Level.Stair(rises: .north, low: 2))
        #expect(Level.garden.height(at: Point(1, 1)) == 0)
        let cascade = Level.cascade
        #expect(cascade.stair(at: Point(1, 4)) == Level.Stair(rises: .north, low: 0))
        #expect(cascade.stair(at: Point(5, 2)) == Level.Stair(rises: .north, low: 1))
        #expect(cascade.height(at: Point(3, 3)) == Level.terraceRise)
        #expect(cascade.terrace(at: Point(3, 0)) == 2)
    }

    @Test("Cascade Falls' stream is crossed only on the footbridge")
    func stream() {
        let cascade = Level.cascade
        var state = SimState(level: cascade)
        state.position = Point(2, 5)
        state.heading = Direction.east.rawValue
        let wet = cascade.execute(.move, in: state)
        #expect(wet.result == .blocked)
        #expect(wet.message == "The stream blocks the way. Cross on the footbridge.")
        state.position = Point(2, 3)
        #expect(cascade.execute(.move, in: state).position == Point(3, 3))
    }
}

@Suite("Programs")
struct ProgramTests {
    @Test("Loop problems", arguments: [
        ("loop2 move", "Every Loop needs an End loop after it."),
        ("endloop move", "End loop needs a Loop card before it."),
        ("loop2 loop3 move endloop endloop", "Loops cannot sit inside other loops yet."),
    ])
    func loopProblems(keys: String, message: String) {
        let program = Program(main: .init(keys: keys))
        #expect(program.problem(for: .meadow) == message)
        #expect(throws: ProgramProblem(message: message)) { try program.steps(for: .meadow) }
    }

    @Test("Stitch problems")
    func stitchProblems() {
        let terraces = Level.terraces
        #expect(Program(main: [.stitch]).problem(for: terraces) == "Add cards to the Stitch routine first.")
        #expect(Program(main: [.stitch], routine: [.stitch]).problem(for: terraces) == "A Stitch routine cannot call itself.")
        #expect(Program(main: [.move], routine: [.endLoop]).problem(for: terraces)
            == "Stitch routine: End loop needs a Loop card before it.")
        // Levels without a routine ignore it.
        #expect(Program(main: [.move], routine: [.endLoop]).problem(for: .garden) == nil)
    }

    @Test("A problem blocks on the first step")
    func problemBlocks() {
        var run = Run(level: .meadow, program: Program(main: [.loop(times: 2), .move]))
        #expect(!run.isFinished)
        #expect(run.advance() != nil)
        #expect(run.state.result == .blocked)
        #expect(run.state.message == "Every Loop needs an End loop after it.")
        #expect(run.isFinished)
        #expect(run.advance() == nil)
    }

    @Test("Loops repeat their cards and keep each step's card")
    func unrolls() throws {
        let program = Program(main: .init(keys: "move loop3 left move endloop drop"))
        let steps = try program.steps(for: .meadow)
        #expect(steps.map(\.command.key) == "move left move left move left move drop".split(separator: " ").map(String.init))
        #expect(steps.map(\.card) == [0, 2, 3, 2, 3, 2, 3, 5])
        #expect(steps.allSatisfy { $0.routineCard == nil })
    }

    @Test("Stitch cards run the routine, loops included")
    func stitches() throws {
        let program = Program(main: [.move, .stitch, .drop], routine: .init(keys: "loop2 left endloop move"))
        let steps = try program.steps(for: .terraces)
        #expect(steps.map(\.command) == [.move, .turnLeft, .turnLeft, .move, .drop])
        #expect(steps.map(\.card) == [0, 1, 1, 1, 2])
        #expect(steps.map(\.routineCard) == [nil, 1, 1, 3, nil])
    }

    @Test("A Stitch card on a level without a routine is unknown")
    func unknownStitch() {
        var run = Run(level: .garden, program: Program(main: [.stitch]))
        run.advance()
        #expect(run.state.result == .blocked)
        #expect(run.state.message == "Unknown command.")
    }

    @Test("An empty program is already finished")
    func empty() {
        var run = Run(level: .garden, program: Program())
        #expect(run.isFinished)
        #expect(run.advance() == nil)
        #expect(run.state.message == "Tap a command to add it.")
    }

    @Test("Running out of cards says so")
    func ended() {
        var run = Run(level: .garden, program: Program(main: [.move]))
        run.finish()
        #expect(run.state.result == .ready)
        #expect(run.state.message == Run.endedMessage)
        #expect(run.isFinished)
    }

    @Test("Advance returns the state before the step")
    func advanceReturnsBefore() {
        var run = Run(level: .garden, program: Program(main: [.move, .turnLeft]))
        let before = run.advance()
        #expect(before?.position == Point(0, 2))
        #expect(run.state.position == Point(1, 2))
        #expect(run.current == 0)
        #expect(run.highlighted?.card == 0)
        run.advance()
        #expect(run.state.heading == 0)
        #expect(run.state.facing == .north)
    }
}

@Suite("Moves the web trace never reaches")
struct EdgeMoveTests {
    @Test("The courier keeps to paths, stairs and bridges")
    func keepsToWalkways() {
        // Garden Workshop's start is on the path; north of it is grass.
        var state = SimState(level: .garden)
        state.heading = Direction.north.rawValue
        let next = Level.garden.execute(.move, in: state)
        #expect(next.result == .blocked)
        #expect(next.message == "Keep to the path, stairs and bridges.")
        #expect(next.position == Level.garden.start)
        // Stairs, bridges and filled water are walkways without being paved.
        #expect(Level.canal.isWalkway(Point(2, 2)))
        #expect(Level.canal.isWalkway(Point(4, 1)))
        #expect(Level.cascade.isWalkway(Point(3, 3)))
        #expect(Level.terraces.isWalkway(Point(5, 5)))
        #expect(!Level.crates.isWalkway(Point(3, 4)))
        #expect(Level.crates.isWalkway(Point(3, 4), filled: [Point(3, 4)]))
    }

    @Test("The windmill blocks")
    func windmill() {
        var state = SimState(level: .meadow)
        state.position = Point(1, 0)
        state.heading = Direction.west.rawValue
        let next = Level.meadow.execute(.move, in: state)
        #expect(next.result == .blocked)
        #expect(next.message == "The windmill blocks the way.")
        #expect(next.position == Point(1, 0))
    }

    @Test("A crate cannot be pushed into another")
    func crateIntoCrate() {
        var state = SimState(level: .crates)
        state.position = Point(0, 6)
        state.heading = Direction.east.rawValue
        state = Level.crates.execute(.move, in: state)
        #expect(state.result == .ready)
        #expect(state.crates == [Point(3, 6), Point(2, 6)])
        state = Level.crates.execute(.move, in: state)
        #expect(state.result == .blocked)
        #expect(state.message == "Another crate stops it.")
        #expect(state.position == Point(1, 6))
        #expect(state.crates == [Point(3, 6), Point(2, 6)])
    }

    @Test("A crate cannot be pushed onto the cell")
    func crateOntoCell() {
        var state = SimState(level: .crates)
        state.position = Point(2, 7)
        state.heading = Direction.north.rawValue
        state.crates = [Point(2, 6), Point(1, 6)]
        let next = Level.crates.execute(.move, in: state)
        #expect(next.result == .blocked)
        #expect(next.message == "Keep the crate off the cell and the socket.")
    }

    @Test("A crate cannot be pushed onto the socket")
    func crateOntoSocket() {
        // On the paved approach to the socket, over water the other crate has filled.
        var state = SimState(level: .crates)
        state.position = Point(3, 3)
        state.heading = Direction.north.rawValue
        state.crates = [Point(3, 2), nil]
        state.filled = [Point(3, 3)]
        let next = Level.crates.execute(.move, in: state)
        #expect(next.result == .blocked)
        #expect(next.message == "Keep the crate off the cell and the socket.")
        #expect(next.crates == [Point(3, 2), nil])
    }
}

extension Level: CustomTestStringConvertible {
    public var testDescription: String { name }
}

@Suite("Commands")
struct CommandTests {
    @Test("Keys round-trip")
    func keys() {
        let all: [Command] = [.move, .turnLeft, .turnRight, .pickUp, .drop, .useLever, .endLoop, .stitch]
            + Command.loopTimes.map { .loop(times: $0) }
        for command in all {
            #expect(Command(key: command.key) == command)
        }
        #expect(Command(key: "loop1") == nil)
        #expect(Command(key: "loop6") == nil)
        #expect(Command(key: "jump") == nil)
    }

    @Test("Loop counts cycle from 2 to 5")
    func loopCounts() {
        #expect(Command.loop(times: 2).withNextLoopCount == .loop(times: 3))
        #expect(Command.loop(times: 5).withNextLoopCount == .loop(times: 2))
        #expect(Command.move.withNextLoopCount == .move)
        #expect(Command.loop(times: 4).label == "Loop ×4")
        #expect(Command.loop(times: 4).paletteLabel == "Loop")
    }
}

@Suite("Windmill Bridges")
struct MillTests {
    let mill = Level.mill

    @Test("The solution wins however the windmill sets the bridges")
    func everyArrangement() {
        #expect(Run.arrangements(of: mill).count == 8)
        for raised in Run.arrangements(of: mill) {
            var run = Run(level: mill, program: mill.solution, raised: raised)
            run.finish()
            #expect(run.state.result == .won, "fails with \(raised) raised")
        }
    }

    @Test("A win that depends on the bridges does not count")
    func lucky() {
        // Pulling every lever works only when every bridge starts up.
        let program = Program(main: .init(keys: "pick loop3 move move left lever move move right endloop drop"))
        var lucky = Run(level: mill, program: program, raised: mill.bridges)
        lucky.finish()
        #expect(lucky.state.load == .delivered)
        #expect(lucky.state.result == .blocked)
        #expect(lucky.state.message == Run.luckyMessage)

        var unlucky = Run(level: mill, program: program, raised: [])
        unlucky.finish()
        #expect(unlucky.state.result == .blocked)
        #expect(unlucky.state.message == "The bridge is up. Use the lever to lower it.")
    }

    @Test("A lever raises its bridge again when it is down")
    func leverToggles() {
        var state = SimState(level: mill, raised: [])
        state.position = Point(0, 2)
        state.heading = Direction.east.rawValue
        #expect(!mill.isBridgeUpAhead(in: state))
        let raised = mill.execute(.useLever, in: state)
        #expect(raised.raised == [Point(1, 2)])
        #expect(mill.isBridgeUpAhead(in: raised))
        #expect(mill.execute(.useLever, in: raised).raised.isEmpty)
        state.position = Point(0, 1)
        #expect(mill.execute(.useLever, in: state).message == "Stand on a lever tile to use it.")
    }

    @Test("An If card's cards run only while the bridge ahead is up")
    func ifRuns() throws {
        let program = Program(main: .init(keys: "pick move move left ifup lever endif move"))
        let up = try program.steps(for: mill, from: SimState(level: mill, raised: [Point(1, 2)]))
        #expect(up.map(\.command.key) == ["pick", "move", "move", "left", "lever", "move"])
        #expect(up.map(\.card) == [0, 1, 2, 3, 5, 7])
        let down = try program.steps(for: mill, from: SimState(level: mill, raised: []))
        #expect(down.map(\.command.key) == ["pick", "move", "move", "left", "move"])
    }

    @Test("If problems", arguments: [
        ("ifup move", "Every If needs an End if after it."),
        ("endif", "End if needs an If card before it."),
        ("ifup ifup endif endif", "An If cannot sit inside another If."),
        ("loop2 ifup endloop endif", "Close the If with End if before End loop."),
        ("ifup loop2 endif endloop", "Close the loop with End loop before End if."),
    ])
    func ifProblems(keys: String, message: String) {
        #expect(Program(main: .init(keys: keys)).problem(for: mill) == message)
    }

    @Test("Ifs and loops nest in each other")
    func nesting() {
        #expect(Program(main: .init(keys: "loop2 ifup move endif endloop")).problem(for: mill) == nil)
        #expect(Program(main: .init(keys: "ifup loop2 move endloop endif")).problem(for: mill) == nil)
        #expect(Command(key: "ifup") == .ifBridgeUp)
        #expect(Command.endIf.key == "endif")
    }
}

@Suite("Hedge Maze")
struct MazeTests {
    let maze = Level.maze

    @Test("The spiral runs from the corner to the socket in the middle")
    func board() {
        #expect(maze.width == 10 && maze.depth == 10)
        #expect(maze.socket == Point(5, 4))
        #expect(maze.tile(at: Point(6, 6)) == "w")
        #expect(maze.path.count == 59)
    }

    @Test("A While card moves until the way ahead is blocked")
    func whileRuns() throws {
        let steps = try Program(main: .init(keys: "while move endwhile right")).steps(for: maze)
        #expect(steps.map(\.command.key) == Array(repeating: "move", count: 9) + ["right"])
        #expect(steps.map(\.card) == Array(repeating: 1, count: 9) + [3])
    }

    @Test("A While whose cards never block stops after its limit")
    func whileLimit() throws {
        // Facing north the way is clear; one turn faces the hedge to the east, and the While ends.
        let steps = try Program(main: .init(keys: "while right endwhile")).steps(for: maze)
        #expect(steps.map(\.command) == [.turnRight])
        let spinning = try Program(main: .init(keys: "move while right right right right endwhile"))
            .steps(for: maze)
        #expect(spinning.count == 1 + 4 * Program.whileLimit)
    }

    @Test("Counting the straights does not fit in the queue")
    func needsWhile() {
        #expect(maze.solution.main.contains(.whileClear))
        #expect(maze.solution.main.count == maze.limit)
    }

    @Test("While problems", arguments: [
        ("while move", "Every While needs an End while after it."),
        ("endwhile", "End while needs a While card before it."),
        ("while while endwhile endwhile", "A While cannot sit inside another While."),
        ("loop2 while endloop endwhile", "Close the While with End while before End loop."),
        ("while loop2 endwhile endloop", "Close the loop with End loop before End while."),
    ])
    func whileProblems(keys: String, message: String) {
        #expect(Program(main: .init(keys: keys)).problem(for: maze) == message)
    }
}

@Suite("Twin Bridges")
struct TwinsTests {
    let twins = Level.twins

    @Test("The windmill raises one bridge of each pair")
    func arrangements() {
        let arrangements = Run.arrangements(of: twins)
        #expect(arrangements.count == 8)
        #expect(Set(arrangements).count == 8)
        for raised in arrangements {
            #expect(raised.count == 3)
            for pair in twins.bridgePairs { #expect(raised.intersection(pair).count == 1) }
        }
    }

    @Test("The solution wins however the windmill sets the bridges")
    func everyArrangement() {
        for raised in Run.arrangements(of: twins) {
            var run = Run(level: twins, program: twins.solution, raised: raised)
            run.finish()
            #expect(run.state.result == .won, "fails with \(raised) raised")
        }
        #expect(twins.solution.main.count == twins.limit)
    }

    @Test("Always going straight or always going round wins only by luck")
    func needsElse() {
        let straight = Program(main: .init(keys: "pick loop3 move move endloop drop"))
        var lucky = Run(level: twins, program: straight, raised: [Point(1, 2), Point(3, 2), Point(5, 2)])
        lucky.finish()
        #expect(lucky.state.load == .delivered)
        #expect(lucky.state.message == Run.luckyMessage)

        let round = Program(main: .init(keys: "pick loop3 left move right move move right move left endloop drop"))
        var blocked = Run(level: twins, program: round, raised: [Point(1, 2), Point(3, 3), Point(5, 3)])
        blocked.finish()
        #expect(blocked.state.result == .blocked)
        #expect(blocked.state.message == "The bridge is up. Cross by its twin.")
    }

    @Test("An If runs its cards when the bridge is up, and its Else cards when it is down")
    func elseRuns() throws {
        let program = Program(main: .init(keys: "ifup left else move endif right"))
        let up = try program.steps(for: twins, from: SimState(level: twins, raised: [Point(1, 3)]))
        #expect(up.map(\.command) == [.turnLeft, .turnRight])
        #expect(up.map(\.card) == [1, 5])
        let down = try program.steps(for: twins, from: SimState(level: twins, raised: [Point(1, 2)]))
        #expect(down.map(\.command) == [.move, .turnRight])
        #expect(down.map(\.card) == [3, 5])
    }

    @Test("Else problems", arguments: [
        ("else", "Else needs an If card before it."),
        ("ifup move else", "Every If needs an End if after it."),
        ("ifup else else endif", "An If can have only one Else."),
        ("ifup loop2 else endloop endif", "Close the loop with End loop before Else."),
        ("loop2 ifup else endloop endif", "Close the If with End if before End loop."),
        ("ifup else ifup endif endif", "An If cannot sit inside another If."),
    ])
    func elseProblems(keys: String, message: String) {
        #expect(Program(main: .init(keys: keys)).problem(for: twins) == message)
    }

    @Test("Else nests with loops")
    func nesting() {
        #expect(Program(main: .init(keys: "loop2 ifup move else left endif endloop")).problem(for: twins) == nil)
        #expect(Program(main: .init(keys: "ifup loop2 move endloop else loop3 move endloop endif")).problem(for: twins) == nil)
        #expect(Command(key: "else") == .otherwise)
        #expect(Command.otherwise.label == "Else")
    }
}

@Suite("Millrace Falls")
struct FallsTests {
    let falls = Level.falls

    @Test("The solution wins however the windmill sets the bridges")
    func everyArrangement() {
        #expect(Run.arrangements(of: falls).count == 4)
        for raised in Run.arrangements(of: falls) {
            var run = Run(level: falls, program: falls.solution, raised: raised)
            run.finish()
            #expect(run.state.result == .won, "fails with \(raised) raised")
        }
        #expect(falls.solution.main.count == falls.limit)
    }

    @Test("The river and its bridges sit at their terrace's height")
    func heights() {
        #expect(falls.height(at: Point(3, 8)) == 0)
        #expect(falls.height(at: Point(3, 4)) == Level.terraceRise)
        #expect(falls.height(at: Point(0, 5)) == Level.terraceRise)
        #expect(falls.height(at: Point(8, 1)) == 2 * Level.terraceRise)
        #expect(falls.height(at: Point(4, 1)) == 2 * Level.terraceRise)
    }

    @Test("The river, raised bridges and the windmill block the way")
    func blocking() {
        var state = SimState(level: falls, raised: [Point(4, 8), Point(4, 4)])
        #expect(falls.execute(.move, in: state).message == "The bridge is up. Cross by its twin.")
        state.position = Point(2, 9)
        #expect(falls.execute(.move, in: state).message == "The river blocks the way. Cross on a bridge.")
        state.position = Point(6, 1)
        #expect(falls.execute(.move, in: state).message == "The windmill blocks the way.")
    }

    @Test("Climbing without choosing a bridge wins only by luck")
    func needsElse() {
        let straight = Program(main: .init(keys: "pick loop2 move move move move endloop drop"))
        var lucky = Run(level: falls, program: straight, raised: [Point(3, 8), Point(3, 4)])
        lucky.finish()
        #expect(lucky.state.load == .delivered)
        #expect(lucky.state.message == Run.luckyMessage)
    }
}
