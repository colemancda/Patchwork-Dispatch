/// A command card the player places in a queue.
public enum Command: Hashable, Sendable {
    case move
    case turnLeft
    case turnRight
    case pickUp
    case drop
    case useLever
    /// Runs the cards up to the next `endLoop` this many times (2 through 5).
    case loop(times: Int)
    case endLoop
    /// Runs the Stitch routine's cards in place of this card.
    case stitch
    /// Runs the cards up to the next `endIf` only when the bridge ahead of the courier is raised.
    case ifBridgeUp
    /// Ends an If card's cards and starts those that run instead when the bridge ahead is down.
    case otherwise
    case endIf
    /// Runs the cards up to the next `endWhile` again and again while the tile ahead is free to walk onto.
    case whileClear
    case endWhile

    /// The repeat counts a Loop card can show; a new Loop card starts at the first.
    public static let loopTimes = 2...5

    /// The symbol drawn on the card.
    public var symbol: String {
        switch self {
        case .move: "↑"
        case .turnLeft: "↶"
        case .turnRight: "↷"
        case .pickUp: "◇"
        case .drop: "↓"
        case .useLever: "↧"
        case .loop: "⟳"
        case .endLoop: "⟲"
        case .stitch: "❖"
        case .ifBridgeUp: "?"
        case .otherwise: "⑂"
        case .endIf: "⌟"
        case .whileClear: "↻"
        case .endWhile: "⤺"
        }
    }

    /// The card's label in a queue.
    public var label: String {
        switch self {
        case .move: "Move"
        case .turnLeft: "Turn left"
        case .turnRight: "Turn right"
        case .pickUp: "Pick up"
        case .drop: "Drop"
        case .useLever: "Use lever"
        case .loop(let times): "Loop ×\(times)"
        case .endLoop: "End loop"
        case .stitch: "Stitch"
        case .ifBridgeUp: "If bridge up"
        case .otherwise: "Else"
        case .endIf: "End if"
        case .whileClear: "While clear"
        case .endWhile: "End while"
        }
    }

    /// The card's label in the palette, where a Loop card has no count yet.
    public var paletteLabel: String {
        if case .loop = self { return "Loop" }
        return label
    }

    public var isLoopCard: Bool {
        switch self {
        case .loop, .endLoop: true
        default: false
        }
    }

    public var isIfCard: Bool {
        self == .ifBridgeUp || self == .otherwise || self == .endIf
    }

    public var isWhileCard: Bool {
        self == .whileClear || self == .endWhile
    }

    /// A Loop card with the next repeat count, wrapping from 5 back to 2; other cards are unchanged.
    public var withNextLoopCount: Command {
        guard case .loop(let times) = self else { return self }
        return .loop(times: times >= Command.loopTimes.upperBound ? Command.loopTimes.lowerBound : times + 1)
    }
}

// MARK: - Keys

extension Command: Codable, CustomStringConvertible {
    /// The command's name in the web build and in saves: move, left, right, pick, drop, lever,
    /// loop2 … loop5, endloop, stitch, ifup, else, endif, while, endwhile.
    public var key: String {
        switch self {
        case .move: "move"
        case .turnLeft: "left"
        case .turnRight: "right"
        case .pickUp: "pick"
        case .drop: "drop"
        case .useLever: "lever"
        case .loop(let times): "loop\(times)"
        case .endLoop: "endloop"
        case .stitch: "stitch"
        case .ifBridgeUp: "ifup"
        case .otherwise: "else"
        case .endIf: "endif"
        case .whileClear: "while"
        case .endWhile: "endwhile"
        }
    }

    public init?(key: String) {
        switch key {
        case "move": self = .move
        case "left": self = .turnLeft
        case "right": self = .turnRight
        case "pick": self = .pickUp
        case "drop": self = .drop
        case "lever": self = .useLever
        case "endloop": self = .endLoop
        case "stitch": self = .stitch
        case "ifup": self = .ifBridgeUp
        case "else": self = .otherwise
        case "endif": self = .endIf
        case "while": self = .whileClear
        case "endwhile": self = .endWhile
        default:
            guard key.hasPrefix("loop"), let times = Int(key.dropFirst(4)),
                  Command.loopTimes.contains(times) else { return nil }
            self = .loop(times: times)
        }
    }

    public var description: String { key }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let key = try container.decode(String.self)
        guard let command = Command(key: key) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown command \(key)")
        }
        self = command
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(key)
    }
}

extension [Command] {
    /// Commands from space-separated keys, as the web build writes programs.
    init(keys: String) {
        self = keys.split(separator: " ").map { Command(key: String($0))! }
    }
}
