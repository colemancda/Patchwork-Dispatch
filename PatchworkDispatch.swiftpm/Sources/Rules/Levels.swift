extension Level {
    /// Every level, in the order the game offers them.
    public static let all: [Level] = [.garden, .canal, .meadow, .terraces, .crates, .cascade, .mill, .maze, .twins, .falls]

    public static func level(_ id: ID) -> Level {
        all.first { $0.id == id }!
    }

    static let basicPalette: [Command] = [.move, .turnLeft, .turnRight, .pickUp, .drop]
    static let loopPalette = basicPalette + [.loop(times: Command.loopTimes.lowerBound), .endLoop]

    public static let garden = Level(
        id: .garden,
        name: "Garden Workshop",
        title: "First delivery",
        goal: "Pick up the amber cell and drop it on the teal socket.",
        rows: board(".....", ".##..", ".....", "....."),
        start: Point(0, 2), facing: .east,
        cell: Point(2, 2), socket: Point(2, 0),
        lever: nil, crates: [], hedges: [],
        path: points("0,2 1,2 2,2 3,2 3,1 3,0 2,0"),
        palette: basicPalette,
        limit: 40, routineLimit: nil,
        solution: Program(main: .init(keys: "move move pick move left move move left move drop"))
    )

    public static let canal: Level = {
        let rows = board("uuauu", "..~.s", ".lb..", "..~..", "..~..")
        // The terraces, the arch, the lever tile and the low path to the bridge are paved.
        var path = Set<Point>()
        for (z, row) in rows.enumerated() {
            for (x, token) in row.enumerated() where "ual".contains(token)
                || (z == 3 && x < 2) || (z == 2 && x >= 3) || (z == 1 && x == 4) {
                path.insert(Point(x, z))
            }
        }
        return Level(
            id: .canal,
            name: "Canal Crossing",
            title: "Across the canal",
            goal: "Pick up the cell, use the lever, and deliver across the canal.",
            rows: rows,
            start: Point(0, 3), facing: .east,
            cell: Point(1, 3), socket: Point(3, 0),
            lever: Point(1, 2), crates: [], hedges: [],
            path: path,
            palette: basicPalette + [.useLever],
            limit: 40, routineLimit: nil,
            solution: Program(main: .init(keys: "move pick left move right lever move move move left move move left move drop"))
        )
    }()

    public static let meadow = Level(
        id: .meadow,
        name: "Windmill Steps",
        title: "Up the steps",
        goal: "Pick up the cell and climb the stepping stones to the socket. The queue holds 12 cards, so use a loop.",
        rows: board("w###.", "###..", "##..#", "#..##", "..~##"),
        start: Point(0, 4), facing: .east,
        cell: Point(1, 4), socket: Point(4, 0),
        lever: nil, crates: [], hedges: [],
        path: points("0,4 1,4 1,3 2,3 2,2 3,2 3,1 4,1 4,0"),
        palette: loopPalette,
        limit: 12, routineLimit: nil,
        solution: Program(main: .init(keys: "move pick loop3 left move right move endloop left move drop"))
    )

    public static let terraces: Level = {
        // Four terrace levels, highest at the back left, with three flights of stairs.
        let stairs: [Point: Character] = [Point(5, 5): "n", Point(3, 5): "w", Point(1, 3): "n"]
        let rows: [[Character]] = (0..<8).map { z in
            (0..<8).map { x in
                if let stair = stairs[Point(x, z)] { return stair }
                let level = z >= 6 ? 0 : x >= 4 ? 1 : z >= 3 ? 2 : 3
                return Character(String(level))
            }
        }
        return Level(
            id: .terraces,
            name: "Stitch Terraces",
            title: "Up the terraces",
            goal: "Climb three flights of stairs. The main queue holds 9 cards, so record the climb once as a Stitch routine and call it.",
            rows: rows,
            start: Point(7, 7), facing: .west,
            cell: Point(6, 7), socket: Point(1, 2),
            lever: nil, crates: [],
            hedges: points("7,6 4,7 0,7 7,3 6,0 3,3 0,4 3,0 4,2"),
            path: points("7,7 6,7 6,6 5,6 5,5 5,4 4,4 4,5 3,5 2,5 2,4 1,4 1,3 1,2"),
            palette: loopPalette + [.stitch],
            limit: 9, routineLimit: 6,
            solution: Program(
                main: .init(keys: "move pick right stitch left stitch right stitch drop"),
                routine: .init(keys: "move left move right move move")
            )
        )
    }()

    public static let crates = Level(
        id: .crates,
        name: "Crate Quay",
        title: "Fill the channel",
        goal: "Push crates into the water to build a bridge. Crates can be pushed, never pulled.",
        rows: board(
            ".#....#.",
            "#...#..#",
            "#...#.#.",
            "~~~~~~~~",
            "~~~~~~~~",
            "....#.#.",
            ".....#..",
            "#.....#."
        ),
        start: Point(3, 7), facing: .north,
        cell: Point(2, 5), socket: Point(3, 1),
        lever: nil, crates: [Point(3, 6), Point(1, 6)], hedges: [],
        path: points("3,7 3,6 3,5 2,5 1,5 0,5 0,6 1,6 2,6 2,7 3,3 3,2 3,1"),
        palette: basicPalette,
        limit: 26, routineLimit: nil,
        solution: Program(main: .init(keys: "move move left move pick move move left move left move move right move left move left move move move move move move drop"))
    )

    public static let cascade = Level(
        id: .cascade,
        name: "Cascade Falls",
        title: "Over the falls",
        goal: "Climb two flights of stairs and cross the footbridge over the falling stream to reach the top terrace.",
        rows: board(
            "222~222",
            "222~222",
            "111~1n1",
            "111b111",
            "0n0~000",
            "000~000",
            "000~000"
        ),
        start: Point(0, 6), facing: .north,
        cell: Point(0, 5), socket: Point(5, 0),
        lever: nil, crates: [],
        hedges: points("2,6 6,6 6,4 0,2 2,1 4,0 6,1"),
        path: points("0,6 0,5 1,5 1,4 1,3 2,3 4,3 5,3 5,2 5,1 5,0"),
        palette: loopPalette,
        limit: 20, routineLimit: nil,
        solution: Program(main: .init(keys: "move pick right move left move move right move move move move left move move move drop"))
    )

    public static let mill: Level = {
        var level = Level(
            id: .mill,
            name: "Windmill Bridges",
            title: "If the bridge is up",
            goal: "The windmill raises different bridges each run, and a lever raises a lowered bridge. Pull it only if the bridge is up.",
            rows: board(
                ".~#~.~w",
                ".~.~#~.",
                "lb.~.~.",
                ".~.~.~#",
                ".~lb.~.",
                "#~.~.~.",
                ".~#~lb."
            ),
            start: Point(0, 0), facing: .south,
            cell: Point(0, 0), socket: Point(6, 6),
            lever: nil, crates: [], hedges: [],
            path: points("0,0 0,1 0,2 1,2 2,2 2,3 2,4 3,4 4,4 4,5 4,6 5,6 6,6"),
            palette: loopPalette + [.useLever, .ifBridgeUp, .endIf],
            limit: 13, routineLimit: nil,
            solution: Program(main: .init(keys: "pick loop3 move move left ifup lever endif move move right endloop drop"))
        )
        level.bridgeLevers = [Point(0, 2): Point(1, 2), Point(2, 4): Point(3, 4), Point(4, 6): Point(5, 6)]
        return level
    }()

    public static let maze: Level = {
        // A path spiralling in from the front left corner, each turn to the right, every straight
        // two tiles shorter than the pair before; hedges everywhere else, and a windmill inside.
        var path: [Point] = [Point(0, 9)]
        var heading = Direction.north
        for length in [9, 9, 9, 7, 7, 5, 5, 3, 3, 1] {
            for _ in 0..<length { path.append(path.last! + heading) }
            heading = heading.right
        }
        let walk = Set(path)
        let rows: [[Character]] = (0..<10).map { z in
            (0..<10).map { x in
                let point = Point(x, z)
                return walk.contains(point) ? "." : point == Point(6, 6) ? "w" : "#"
            }
        }
        return Level(
            id: .maze,
            name: "Hedge Maze",
            title: "While the path is clear",
            goal: "Follow the spiral to the socket. Keep moving while the path is clear, then turn.",
            rows: rows,
            start: Point(0, 9), facing: .north,
            cell: Point(0, 9), socket: path.last!,
            lever: nil, crates: [], hedges: [],
            path: walk,
            palette: loopPalette + [.whileClear, .endWhile],
            limit: 12, routineLimit: nil,
            solution: Program(main: .init(keys: "pick loop5 while move endwhile right while move endwhile right endloop drop"))
        )
    }()

    public static let twins: Level = {
        var level = Level(
            id: .twins,
            name: "Twin Bridges",
            title: "If, else",
            goal: "The windmill raises one bridge of each pair. If the bridge ahead is up, go round by its twin. Else, walk straight over.",
            rows: board(
                ".~#~.~w",
                "#~.~#~.",
                ".b.b.b.",
                ".b.b.b.",
                "#~.~#~.",
                ".~#~.~#",
                "#~.~.~."
            ),
            start: Point(0, 3), facing: .east,
            cell: Point(0, 3), socket: Point(6, 3),
            lever: nil, crates: [], hedges: [],
            path: points("0,2 0,3 2,2 2,3 4,2 4,3 6,2 6,3"),
            palette: loopPalette + [.ifBridgeUp, .otherwise, .endIf],
            limit: 17, routineLimit: nil,
            solution: Program(main: .init(keys: "pick loop3 ifup left move right move move right move left else move move endif endloop drop"))
        )
        level.bridgePairs = [[Point(1, 3), Point(1, 2)], [Point(3, 3), Point(3, 2)], [Point(5, 3), Point(5, 2)]]
        return level
    }()

    public static let falls: Level = {
        // Three terraces rising toward the back. The river starts by the windmill on the top one,
        // falls to the middle terrace, runs west across it, falls again, runs east across the lowest
        // terrace and pours off the front of the island. The courier climbs straight up the middle.
        var level = Level(
            id: .falls,
            name: "Millrace Falls",
            title: "Loop, if, else",
            goal: "Loop the climb up the falls. At each river the windmill raises one bridge of the pair: choose yours with If and Else.",
            rows: board(
                "222222m2~2",
                "22222222~2",
                "2222n222~2",
                "11111111~1",
                "~~~bb~~~~1",
                "~111111111",
                "~111n11111",
                "~000000000",
                "~~~bb~0000",
                "00000~0000"
            ),
            start: Point(4, 9), facing: .north,
            cell: Point(4, 9), socket: Point(4, 1),
            lever: nil, crates: [],
            hedges: points("1,9 7,9 8,7 6,5 2,3 7,3 1,1 9,2"),
            path: points("3,9 4,9 3,7 4,7 3,5 4,5 3,3 4,3 4,1"),
            palette: loopPalette + [.ifBridgeUp, .otherwise, .endIf],
            limit: 19, routineLimit: nil,
            solution: Program(main: .init(keys: "pick loop2 ifup left move right move move right move left else move move endif move move endloop drop"))
        )
        level.bridgePairs = [[Point(4, 8), Point(3, 8)], [Point(4, 4), Point(3, 4)]]
        return level
    }()

    private static func board(_ rows: String...) -> [[Character]] {
        rows.map(Array.init)
    }

    /// Points from space-separated "x,z" pairs.
    private static func points(_ list: String) -> Set<Point> {
        Set(list.split(separator: " ").map { pair in
            let parts = pair.split(separator: ",").map { Int($0)! }
            return Point(parts[0], parts[1])
        })
    }
}
