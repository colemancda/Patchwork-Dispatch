import Rules
import SwiftUI

extension Command {
    /// The SF Symbol drawn on the card, after the key art's icons: an arrow to move, a box to pick
    /// up, an arrow down to drop.
    var systemImage: String {
        switch self {
        case .move: "arrow.up"
        case .turnLeft: "arrow.turn.up.left"
        case .turnRight: "arrow.turn.up.right"
        case .pickUp: "shippingbox"
        case .drop: "arrow.down"
        case .useLever: "arrow.down.to.line"
        case .loop: "repeat"
        case .endLoop: "arrow.uturn.backward"
        case .stitch: "square.stack.3d.up"
        case .ifBridgeUp: "questionmark.diamond"
        case .otherwise: "arrow.triangle.branch"
        case .endIf: "arrow.turn.down.right"
        case .whileClear: "arrow.clockwise"
        case .endWhile: "arrow.uturn.left"
        }
    }
}

/// A card's face: its symbol over its label.
struct CommandFace: View {
    let command: Command
    let label: String
    var iconSize: CGFloat = 17
    var labelSize: CGFloat = 12

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: command.systemImage)
                .font(.system(size: iconSize, weight: .bold))
                .frame(height: iconSize + 2)
            Text(label)
                .font(Theme.font(labelSize))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}
