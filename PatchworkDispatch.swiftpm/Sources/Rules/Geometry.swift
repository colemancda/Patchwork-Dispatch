/// A cell on a level's board: `x` runs east along a row, `z` runs south down the rows.
public struct Point: Hashable, Codable, Sendable, CustomStringConvertible {
    public var x: Int
    public var z: Int

    public init(_ x: Int, _ z: Int) {
        self.x = x
        self.z = z
    }

    public var description: String { "\(x),\(z)" }

    /// The neighbouring cell one step toward `direction`.
    public static func + (point: Point, direction: Direction) -> Point {
        Point(point.x + direction.dx, point.z + direction.dz)
    }

    /// The neighbouring cell one step away from `direction`.
    public static func - (point: Point, direction: Direction) -> Point {
        Point(point.x - direction.dx, point.z - direction.dz)
    }
}

/// A compass direction on the board. North is toward row 0, the back of the board.
public enum Direction: Int, CaseIterable, Codable, Sendable {
    case north, east, south, west

    public var dx: Int {
        switch self {
        case .east: 1
        case .west: -1
        case .north, .south: 0
        }
    }

    public var dz: Int {
        switch self {
        case .south: 1
        case .north: -1
        case .east, .west: 0
        }
    }

    /// The direction a quarter turn anticlockwise, seen from above.
    public var left: Direction { Direction(rawValue: (rawValue + 3) % 4)! }

    /// The direction a quarter turn clockwise, seen from above.
    public var right: Direction { Direction(rawValue: (rawValue + 1) % 4)! }

    /// The direction for any number of quarter turns clockwise from north.
    public init(quarterTurns: Int) {
        self = Direction(rawValue: ((quarterTurns % 4) + 4) % 4)!
    }
}
