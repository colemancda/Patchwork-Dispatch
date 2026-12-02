#if canImport(UIKit)
import UIKit
#else
import Foundation
#endif

/// The web build's canvas-painted textures, redrawn with Core Graphics from the same seeds, so the
/// rock walls, stair paving and crates match.
@MainActor
enum PaintedTextures {
    /// The height of wall one rock texture repeat covers (it is one metre wide).
    static let wallUnits: Float = 1.25

    /// Earth wall: layered strata, embedded pebbles and a mossy lip with drips at the top. Wraps sideways.
    static let wall: UIImage = paint(width: 512, height: 640) { g, size in
        var random = SeededRandom(7)
        let (w, h) = (size.width, size.height)
        linearGradient(g, colors: [(0xC97A3E, 1), (0xB86A33, 1), (0x9C5A30, 1)], locations: [0, 0.5, 1],
                       from: .zero, to: CGPoint(x: 0, y: h))
        func wrap(_ draw: () -> Void) {
            for dx in [-w, 0, w] {
                g.saveGState(); g.translateBy(x: dx, y: 0); draw(); g.restoreGState()
            }
        }
        // Soft blotches.
        for _ in 0..<70 {
            let x = random.next() * w, y = random.next() * h, r = 18 + random.next() * 50
            wrap {
                let light = random.next() > 0.5
                let color: (UInt32, CGFloat) = light ? (0xEBA05F, 0.22) : (0x6E371E, 0.2)
                radialGradient(g, inner: color, center: CGPoint(x: x, y: y), radius: r)
            }
        }
        // Wavy strata lines.
        for row in 0..<7 {
            let y0 = 150 + CGFloat(row) * 72 + random.next() * 20, amp = 4 + random.next() * 6, phase = random.next() * 6
            for (color, offset, width) in [(rgba(0x582E1A, 0.55), CGFloat(0), CGFloat(3)), (rgba(0xF4B06E, 0.35), 4, 2)] {
                g.setStrokeColor(color); g.setLineWidth(width)
                g.beginPath()
                for x in stride(from: CGFloat(0), through: w, by: 8) {
                    let y = y0 + offset + sin(x / w * .pi * 4 + phase) * amp
                    x == 0 ? g.move(to: CGPoint(x: x, y: y)) : g.addLine(to: CGPoint(x: x, y: y))
                }
                g.strokePath()
            }
        }
        // Pebbles and flat stones.
        for _ in 0..<46 {
            let x = random.next() * w, y = 120 + random.next() * (h - 140), rx = 9 + random.next() * 26
            let ry = rx * (0.4 + random.next() * 0.35), tone = 118 + random.next() * 55
            wrap {
                g.setFillColor(UIColor(red: tone / 255, green: (tone - 4) / 255, blue: (tone - 12) / 255, alpha: 1).cgColor)
                ellipse(g, x, y, rx, ry, rotation: (random.next() - 0.5) * 0.3); g.fillPath()
                g.setFillColor(rgba(0xFFFFFF, 0.22))
                ellipse(g, x - rx * 0.1, y - ry * 0.35, rx * 0.75, ry * 0.4); g.fillPath()
                g.setStrokeColor(rgba(0x37281E, 0.55)); g.setLineWidth(2)
                ellipse(g, x, y, rx, ry); g.strokePath()
            }
        }
        // Fine grain.
        for _ in 0..<5200 {
            let x = random.next() * w, y = random.next() * h
            g.setFillColor(random.next() > 0.5 ? rgba(0xFFD6A0, 0.16) : rgba(0x462314, 0.2))
            g.fill(CGRect(x: x, y: y, width: 2 + random.next() * 2, height: 2))
        }
        // Mossy lip with drips.
        wrap {
            g.setFillColor(rgba(0x6F8F3E, 1))
            g.beginPath(); g.move(to: .zero)
            for x in stride(from: CGFloat(0), through: w, by: 16) {
                g.addLine(to: CGPoint(x: x, y: 36 + sin(x * 0.09) * 8 + random.next() * 16))
            }
            g.addLine(to: CGPoint(x: w, y: 0)); g.fillPath()
        }
        for _ in 0..<16 {
            let x = random.next() * w, length = 30 + random.next() * 70, width = 6 + random.next() * 9
            wrap {
                g.setFillColor(rgba(0x5F8337, 1))
                g.beginPath()
                g.move(to: CGPoint(x: x - width, y: 30)); g.addLine(to: CGPoint(x: x + width, y: 30))
                g.addLine(to: CGPoint(x: x + width * 0.45, y: 40 + length))
                g.addQuadCurve(to: CGPoint(x: x - width * 0.45, y: 40 + length), control: CGPoint(x: x, y: 52 + length))
                g.fillPath()
            }
        }
        for _ in 0..<90 {
            let x = random.next() * w, y = 4 + random.next() * 34
            // Like the web build, each wrapped copy draws its own colour and size.
            wrap {
                g.setFillColor(rgba(random.next() > 0.5 ? 0x93B552 : 0x4F7430, 1))
                let rx = 6 + random.next() * 8
                ellipse(g, x, y, rx, 3 + random.next() * 3); g.fillPath()
            }
        }
        g.setFillColor(rgba(0x28190A, 0.28)); g.fill(CGRect(x: 0, y: 36, width: w, height: 4))
    }

    /// Paving for stair treads: sandy slabs with mortar joints, wear and chips.
    static let tread = step(riser: false)
    /// The darker brick faces of stair risers.
    static let riser = step(riser: true)

    private static func step(riser: Bool) -> UIImage {
        paint(width: 256, height: 256) { g, size in
            var random = SeededRandom(riser ? 21 : 5)
            let s = size.width
            g.setFillColor(rgba(riser ? 0xB98655 : 0xE2BD86, 1)); g.fill(CGRect(x: 0, y: 0, width: s, height: s))
            let rows = riser ? 2 : 3, columns = 2, rowHeight = s / CGFloat(rows), slab = s / CGFloat(columns)
            for r in 0..<rows {
                for k in 0...columns {
                    let x = CGFloat(k) * slab - (r % 2 == 1 ? slab / 2 : 0) + (random.next() - 0.5) * 6
                    let y = CGFloat(r) * rowHeight, tone = random.next() * 22 - 11
                    let (cr, cg, cb): (CGFloat, CGFloat, CGFloat) = riser ? (186, 134, 88) : (228, 190, 134)
                    g.setFillColor(UIColor(red: (cr + tone) / 255, green: (cg + tone) / 255, blue: (cb + tone) / 255, alpha: 1).cgColor)
                    g.fill(CGRect(x: x + 4, y: y + 4, width: slab - 8, height: rowHeight - 8))
                    g.setFillColor(rgba(0xFFF5D7, 0.28)); g.fill(CGRect(x: x + 4, y: y + 4, width: slab - 8, height: 5))
                    g.setFillColor(rgba(0x5A3719, 0.22)); g.fill(CGRect(x: x + 4, y: y + rowHeight - 12, width: slab - 8, height: 8))
                }
            }
            g.setStrokeColor(rgba(riser ? 0x6E4527 : 0xA07A4C, 1)); g.setLineWidth(5)
            for r in 0...rows {
                g.move(to: CGPoint(x: 0, y: CGFloat(r) * rowHeight)); g.addLine(to: CGPoint(x: s, y: CGFloat(r) * rowHeight))
            }
            for r in 0..<rows {
                for k in 0...columns {
                    let x = CGFloat(k) * slab - (r % 2 == 1 ? slab / 2 : 0)
                    g.move(to: CGPoint(x: x, y: CGFloat(r) * rowHeight)); g.addLine(to: CGPoint(x: x, y: CGFloat(r + 1) * rowHeight))
                }
            }
            g.strokePath()
            for _ in 0..<2600 {
                g.setFillColor(random.next() > 0.5 ? rgba(0xFFEBBE, 0.2) : rgba(0x502D14, 0.22))
                g.fill(CGRect(x: random.next() * s, y: random.next() * s, width: 2, height: 2))
            }
            for _ in 0..<9 {
                g.setStrokeColor(rgba(0x462814, 0.5)); g.setLineWidth(1.5)
                let x = random.next() * s, y = random.next() * s
                g.move(to: CGPoint(x: x, y: y))
                g.addLine(to: CGPoint(x: x + (random.next() - 0.5) * 30, y: y + (random.next() - 0.5) * 30))
                g.strokePath()
            }
            if !riser {
                g.setFillColor(rgba(0x6F8F3E, 0.5))
                for _ in 0..<14 {
                    let x = random.next() * s, y = random.next() * s
                    ellipse(g, x, y, 4 + random.next() * 7, 2 + random.next() * 3); g.fillPath()
                }
            }
        }
    }

    /// Painted planks with iron-banded edges, for the crates and for the planks that fill the water.
    static let crate: UIImage = paint(width: 256, height: 256) { g, size in
        var random = SeededRandom(11)
        let s = size.width
        g.setFillColor(rgba(0xC98D52, 1)); g.fill(CGRect(x: 0, y: 0, width: s, height: s))
        for i in 0..<5 {
            let y = CGFloat(i) * s / 5, tone = random.next() * 26 - 13
            g.setFillColor(UIColor(red: (205 + tone) / 255, green: (146 + tone) / 255, blue: (86 + tone) / 255, alpha: 1).cgColor)
            g.fill(CGRect(x: 0, y: y + 2, width: s, height: s / 5 - 4))
            g.setFillColor(rgba(0xFFE6B4, 0.25)); g.fill(CGRect(x: 0, y: y + 2, width: s, height: 4))
            g.setStrokeColor(rgba(0x6E3E1E, 0.45)); g.setLineWidth(1.5)
            for _ in 0..<4 {
                let gy = y + 8 + random.next() * (s / 5 - 16)
                let c1 = gy + random.next() * 5, c2 = gy - random.next() * 5, end = gy + random.next() * 4
                g.move(to: CGPoint(x: 0, y: gy))
                g.addCurve(to: CGPoint(x: s, y: end), control1: CGPoint(x: s * 0.3, y: c1), control2: CGPoint(x: s * 0.6, y: c2))
                g.strokePath()
            }
            g.setFillColor(rgba(0x6A4024, 1)); g.fill(CGRect(x: 0, y: y, width: s, height: 3))
        }
        g.setFillColor(rgba(0x5A5A58, 1))
        for rect in [CGRect(x: 0, y: 0, width: 26, height: s), CGRect(x: s - 26, y: 0, width: 26, height: s),
                     CGRect(x: 0, y: 0, width: s, height: 24), CGRect(x: 0, y: s - 24, width: s, height: 24)] {
            g.fill(rect)
        }
        g.setFillColor(rgba(0x8B8A84, 1))
        for (x, y) in [(13, 13), (s - 13, 13), (13, s - 13), (s - 13, s - 13), (13, s / 2), (s - 13, s / 2)] {
            g.fillEllipse(in: CGRect(x: x - 5, y: y - 5, width: 10, height: 10))
        }
        g.setStrokeColor(rgba(0x1E1914, 0.55)); g.setLineWidth(3); g.stroke(CGRect(x: 2, y: 2, width: s - 4, height: s - 4))
    }

    // MARK: - Drawing helpers

    private static func paint(width: Int, height: Int, _ draw: (CGContext, CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext, size) }
    }

    private static func rgba(_ hex: UInt32, _ alpha: CGFloat) -> CGColor {
        UIColor(hex: hex).withAlphaComponent(alpha).cgColor
    }

    private static func ellipse(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, rotation: CGFloat = 0) {
        // The path isn't part of the saved state: it keeps the turn it was added with.
        g.beginPath()
        g.saveGState()
        g.translateBy(x: x, y: y); g.rotate(by: rotation)
        g.addEllipse(in: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
        g.restoreGState()
    }

    private static func linearGradient(_ g: CGContext, colors: [(UInt32, CGFloat)], locations: [CGFloat],
                                       from: CGPoint, to: CGPoint) {
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: colors.map { rgba($0.0, $0.1) } as CFArray, locations: locations)!
        g.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// A soft spot: `inner` at the centre, fading to nothing at `radius`.
    private static func radialGradient(_ g: CGContext, inner: (UInt32, CGFloat), center: CGPoint, radius: CGFloat) {
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [rgba(inner.0, inner.1), rgba(inner.0, 0)] as CFArray, locations: [0, 1])!
        g.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }
}

/// The web build's Park–Miller generator, so the textures come out the same on every launch.
struct SeededRandom {
    private var seed: Int64

    init(_ seed: Int64) { self.seed = seed }

    mutating func next() -> CGFloat {
        seed = (seed * 16807) % 2147483647
        return CGFloat(seed) / 2147483647
    }
}
