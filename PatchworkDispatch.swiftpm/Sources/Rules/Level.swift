/// One puzzle: its board, where the courier, power cell and socket start, and which cards it offers.
///
/// Boards are rows of tile characters, row 0 at the back. What a character means depends on the level:
/// - Garden Workshop and Windmill Steps: `.` open, `#` raised tile or hedge, `w` windmill, `~` stream.
/// - Canal Crossing: `.` low bank, `u` upper terrace, `a` arch, `s` stairs, `l` lever, `b` drawbridge,
///   `~` canal.
/// - Stitch Terraces: a digit is a terrace's level (0 to 3); `n`, `e`, `s`, `w` are stairs rising
///   toward that side.
/// - Crate Quay: `.` quay, `#` hedge, `~` water that a pushed crate fills.
/// - Cascade Falls: terraces and stairs as on Stitch Terraces, `~` a stream that falls from terrace to
///   terrace, and `b` a footbridge over it, level with the tile to its west.
/// - Hedge Maze: `.` path, `#` hedge, `w` windmill.
/// - Windmill Bridges: `.` meadow, `#` hedge, `w` windmill, `~` canal, `b` drawbridge, `l` the lever
///   that raises and lowers the drawbridge east of it.
/// - Twin Bridges: as Windmill Bridges, with no levers; each canal's drawbridges come in pairs.
/// - Millrace Falls: terraces and stairs as on Stitch Terraces, `~` a river that falls from terrace to
///   terrace, `b` a drawbridge over it (in pairs, as on Twin Bridges), and `m` the windmill.
public struct Level: Identifiable, Sendable {
    public enum ID: String, CaseIterable, Codable, Sendable {
        case garden, canal, meadow, terraces, crates, cascade, mill, maze, twins, falls
    }

    public let id: ID
    public let name: String
    public let title: String
    public let goal: String
    public let rows: [[Character]]
    public let start: Point
    public let facing: Direction
    /// Where the power cell waits.
    public let cell: Point
    /// Where the cell must be dropped.
    public let socket: Point
    /// The tile to stand on to lower the drawbridge (Canal Crossing).
    public let lever: Point?
    /// Where the pushable crates start (Crate Quay).
    public let crates: [Point]
    /// Each lever tile and the drawbridge it raises and lowers (Windmill Bridges). The windmill
    /// raises a different set of them for each run.
    public var bridgeLevers: [Point: Point] = [:]
    /// Pairs of drawbridges side by side over one canal (Twin Bridges). The windmill raises exactly
    /// one of each pair for each run.
    public var bridgePairs: [[Point]] = []
    /// Tiles a hedge stands on (Stitch Terraces; other levels mark hedges in `rows`).
    public let hedges: Set<Point>
    /// Tiles paved as a path rather than grass. With stairs and bridges, the only tiles the courier
    /// walks on.
    public let path: Set<Point>
    /// The cards the palette offers, in order.
    public let palette: [Command]
    /// How many cards the main queue holds.
    public let limit: Int
    /// How many cards the Stitch routine holds, for a level that has one.
    public let routineLimit: Int?
    /// A program that wins, for the Solve button.
    public let solution: Program

    public var width: Int { rows.first?.count ?? 0 }
    public var depth: Int { rows.count }
    public var hasRoutine: Bool { routineLimit != nil }

    /// The drawbridges the windmill works, which a run can find raised or lowered.
    public var bridges: Set<Point> { Set(bridgeLevers.values).union(bridgePairs.joined()) }

    /// The most drawbridges the windmill can raise at once: every lever's, and the first of each pair.
    public var mostRaised: Set<Point> { Set(bridgeLevers.values).union(bridgePairs.compactMap(\.first)) }

    /// Whether the courier could step onto the tile ahead: what a While card asks.
    public func isPathClear(in state: SimState) -> Bool {
        execute(.move, in: state).result != .blocked
    }

    /// Whether the tile ahead of the courier is a raised drawbridge: what an If card asks.
    public func isBridgeUpAhead(in state: SimState) -> Bool {
        state.raised.contains(state.position + state.facing)
    }

    /// The tile character at `point`, or nil off the board.
    public func tile(at point: Point) -> Character? {
        guard rows.indices.contains(point.z), rows[point.z].indices.contains(point.x) else { return nil }
        return rows[point.z][point.x]
    }
}

// MARK: - Heights

extension Level {
    /// How far each Stitch Terraces level rises above the one below.
    public static let terraceRise = 0.65

    /// A flight of stairs on Stitch Terraces.
    public struct Stair: Hashable, Sendable {
        /// The side the stairs rise toward.
        public let rises: Direction
        /// The terrace level at the stairs' foot.
        public let low: Int
    }

    /// Whether the board is built of terraces joined by stairs.
    public var isTerraced: Bool { id == .terraces || id == .cascade || id == .falls }

    /// The stairs at `point`, on a terraced level.
    public func stair(at point: Point) -> Stair? {
        guard isTerraced, let token = tile(at: point), let rises = Direction(stairToken: token) else { return nil }
        let low = tile(at: point - rises).flatMap { Int(String($0)) } ?? 0
        return Stair(rises: rises, low: low)
    }

    /// The height of a tile's walking surface above the lowest tiles.
    public func height(at point: Point) -> Double {
        switch id {
        case .canal:
            return Level.canalHeight(tile(at: point))
        case .terraces, .cascade, .falls:
            guard tile(at: point) != nil else { return 0 }
            if let stair = stair(at: point) {
                return Double(stair.low) * Level.terraceRise + Level.terraceRise / 2
            }
            return Double(terrace(at: point)) * Level.terraceRise
        case .garden, .meadow, .crates, .mill, .maze, .twins:
            return 0
        }
    }

    /// The terrace level a tile stands on. Water, bridges and the windmill have no digit of their
    /// own and take the level of the nearest terrace to their west, or else to their east.
    public func terrace(at point: Point) -> Int {
        for step in [-1, 1] {
            var x = point.x
            while let token = tile(at: Point(x, point.z)) {
                if let level = Int(String(token)) { return level }
                x += step
            }
        }
        return 0
    }

    static func canalHeight(_ token: Character?) -> Double {
        switch token {
        case "u", "a": 1.1
        case "s": 0.55
        default: 0
        }
    }
}

extension Direction {
    init?(stairToken: Character) {
        switch stairToken {
        case "n": self = .north
        case "e": self = .east
        case "s": self = .south
        case "w": self = .west
        default: return nil
        }
    }
}

// MARK: - Movement

extension Level {
    /// What the courier is told when the tile ahead is grass or other ground off its walkways.
    static let offPath = "Keep to the path, stairs and bridges."

    /// Whether the courier may stand on `point`: a paved path tile, stairs, a bridge, or water a
    /// sunken crate has filled.
    public func isWalkway(_ point: Point, filled: Set<Point> = []) -> Bool {
        if path.contains(point) || filled.contains(point) || stair(at: point) != nil { return true }
        switch tile(at: point) {
        // Drawbridges, the footbridge, and Canal Crossing's arch.
        case "b", "a": return true
        // Canal Crossing's stairs; on terraced levels `s` is a flight, found above.
        case "s": return id == .canal
        default: return false
        }
    }

    /// Why the courier cannot step from `from` to the neighbouring `to`, or nil when it can.
    /// Crate Quay's pushes are handled by the simulation, which can change the crates.
    func moveProblem(from: Point, to: Point, bridgeDown: Bool, raised: Set<Point> = []) -> String? {
        if let problem = terrainProblem(from: from, to: to, bridgeDown: bridgeDown, raised: raised) { return problem }
        return isWalkway(to) ? nil : Level.offPath
    }

    /// What in the terrain stops the step, before the courier's walkways are considered.
    private func terrainProblem(from: Point, to: Point, bridgeDown: Bool, raised: Set<Point>) -> String? {
        switch id {
        case .garden, .meadow, .maze:
            switch tile(at: to) {
            case "#": return id == .garden ? "A raised tile blocks the way." : "A hedge blocks the way."
            case "w": return "The windmill blocks the way."
            case "~": return "The stream blocks the way."
            case ".": return nil
            default: return "That move would go off the board."
            }
        case .canal:
            guard let target = tile(at: to) else { return "That move would go off the board." }
            let here = tile(at: from)
            if target == "~" { return "The canal blocks the way." }
            if target == "b" && !bridgeDown { return "The drawbridge is raised. Use the lever first." }
            if (target == "s" || here == "s") && to.x != from.x { return "Approach the stairs from their ends." }
            if abs(Level.canalHeight(target) - Level.canalHeight(here)) > 0.56 { return "Use the stairs to change height." }
            return nil
        case .terraces, .cascade, .falls:
            guard let target = tile(at: to) else { return "That move would go off the board." }
            if hedges.contains(to) { return "A hedge blocks the way." }
            if id == .falls {
                if target == "m" { return "The windmill blocks the way." }
                if target == "~" { return "The river blocks the way. Cross on a bridge." }
                if target == "b" && raised.contains(to) { return "The bridge is up. Cross by its twin." }
            }
            if target == "~" { return "The stream blocks the way. Cross on the footbridge." }
            let dx = to.x - from.x, dz = to.z - from.z
            for point in [to, from] {
                if let stair = stair(at: point), dx * stair.rises.dz != 0 || dz * stair.rises.dx != 0 {
                    return "Approach the stairs from their ends."
                }
            }
            if abs(height(at: to) - height(at: from)) > 0.4 { return "Use the stairs to change height." }
            return nil
        case .mill, .twins:
            switch tile(at: to) {
            case "#": return "A hedge blocks the way."
            case "w": return "The windmill blocks the way."
            case "~": return "The canal blocks the way. Cross on a bridge."
            case "b" where raised.contains(to):
                return id == .mill ? "The bridge is up. Use the lever to lower it." : "The bridge is up. Cross by its twin."
            case ".", "l", "b": return nil
            default: return "That move would go off the board."
            }
        case .crates:
            return nil
        }
    }
}
