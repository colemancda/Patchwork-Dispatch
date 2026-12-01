import SwiftUI

/// The web build's HUD colours and type: ivory panels, ink-brown text, bold rounded system type.
enum Theme {
    static let ink = Color(hex: 0x302B20)
    static let mutedInk = Color(hex: 0x5E5947)
    static let hintInk = Color(hex: 0x615947)
    static let statusInk = Color(hex: 0x4D4939)
    static let blocked = Color(hex: 0x992D1E)
    static let won = Color(hex: 0x23613E)
    static let sky = Color(hex: 0xDCEADD)
    static let link = Color(hex: 0x305C45)

    static let panel = Color(hex: 0xF8EFDA)
    static let panelBorder = Color(hex: 0xD9C8A6)
    static let panelShadow = Color(hex: 0xD2BEA0)
    static let queue = Color(hex: 0xEEE1C6)

    static let button = Color(hex: 0xFFF9EA)
    static let buttonBorder = Color(hex: 0xBDA987)
    static let paletteButton = Color(hex: 0xF9E8B9)
    static let current = Color(hex: 0xF4CA70)
    static let currentBorder = Color(hex: 0x513B17)
    static let selected = Color(hex: 0x2E6263)
    static let loopCard = Color(hex: 0xDCEAD7)
    static let loopBorder = Color(hex: 0x7EA08A)
    static let stitchCard = Color(hex: 0xE8DCF0)
    static let stitchBorder = Color(hex: 0x9A82AD)
    static let leverCard = Color(hex: 0xCCE4D9)
    static let ifCard = Color(hex: 0xF6DCC8)
    static let ifBorder = Color(hex: 0xC48E6A)
    static let whileCard = Color(hex: 0xD6E4F2)
    static let whileBorder = Color(hex: 0x7F9DBE)

    static let go = Color(hex: 0x356747)
    static let goBorder = Color(hex: 0x264D33)
    static let pause = Color(hex: 0xAD4B37)
    static let step = Color(hex: 0xE9C576)
    static let reset = Color(hex: 0xE9DFEC)
    static let solve = Color(hex: 0xCFE3EA)
    static let solveBorder = Color(hex: 0x7EA5B4)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// The HUD's chunky buttons: a filled, outlined rounded rectangle at least 44 points tall.
struct PadButtonStyle: ButtonStyle {
    var fill = Theme.button
    var border = Theme.buttonBorder
    var text = Theme.ink
    var minHeight: CGFloat = 44
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(12))
            .foregroundStyle(text)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(fill, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(border, lineWidth: 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.48)
            .contentShape(RoundedRectangle(cornerRadius: 9))
    }
}
