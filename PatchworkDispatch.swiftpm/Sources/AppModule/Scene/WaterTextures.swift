#if canImport(UIKit)
import UIKit
#else
import Foundation
#endif

/// Painted textures for water, made once at launch: a rippled surface with a light caustic net and
/// its normal map, streaks for falling water, and the soft dots the sparkle and mist particles use.
/// Every texture tiles, so the water can slide across it without a seam.
enum WaterTextures {
    /// The surface's caustic net over `base`, a 256-pixel tile. Pass the same base to share one image.
    @MainActor static func surface(_ base: UInt32) -> UIImage {
        if let image = surfaces[base] { return image }
        let field = Caustics.shared
        let deep = rgb(base).map { $0 * 0.86 }, light = rgb(0xC6F0EC)
        let image = pixels(width: field.size, height: field.size) { x, y in
            let i = y * field.size + x
            // Slow swells of deeper colour, then the bright net where two cells meet.
            let swell = 0.5 + 0.5 * sin(Double(x) / Double(field.size) * 2 * .pi) * cos(Double(y) / Double(field.size) * 4 * .pi)
            let body = zip(rgb(base), deep).map { $0 + ($1 - $0) * swell * 0.6 }
            let line = field.line[i]
            return zip(body, light).map { $0 + ($1 - $0) * line * 0.7 } + [1]
        }
        surfaces[base] = image
        return image
    }

    @MainActor private static var surfaces: [UInt32: UIImage] = [:]

    /// The surface's normal map: each cell of the net bulges a little, so light catches its rims.
    @MainActor static let normal: UIImage = {
        let field = Caustics.shared, n = field.size
        func height(_ x: Int, _ y: Int) -> Double { field.height[((y + n) % n) * n + (x + n) % n] }
        return pixels(width: n, height: n) { x, y in
            let dx = (height(x + 1, y) - height(x - 1, y)) * 4
            let dy = (height(x, y + 1) - height(x, y - 1)) * 4
            let length = (dx * dx + dy * dy + 1).squareRoot()
            return [(-dx / length) * 0.5 + 0.5, (-dy / length) * 0.5 + 0.5, (1 / length) * 0.5 + 0.5, 1]
        }
    }()

    /// Pale streaks of falling water on clear ground, tiling top to bottom: laid over a fall and
    /// slid downward.
    static let streaks: UIImage = paintStreaks(seed: 9721, base: 0x8FD3D6, baseAlpha: 0.0, streak: 0xF1FCF8, count: 46)

    /// The body of a fall: translucent water with darker and lighter runs, tiling top to bottom.
    static let fall: UIImage = paintStreaks(seed: 4421, base: 0x5FB2BE, baseAlpha: 0.82, streak: 0xB9E6E2, count: 30)

    /// A near-white sheet with faint runs, for a fall coloured by its own vertices.
    static let sheet: UIImage = paintStreaks(seed: 6113, base: 0xE6F1F0, baseAlpha: 1, streak: 0xFFFFFF, count: 34)

    /// A small four-pointed glint for sparkles on the water.
    static let sparkle: UIImage = {
        let size = 32.0
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format(opaque: false)).image { context in
            let g = context.cgContext
            let centre = CGPoint(x: size / 2, y: size / 2)
            let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray,
                                  locations: [0, 1])!
            g.drawRadialGradient(glow, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: size * 0.22, options: [])
            g.setFillColor(UIColor.white.cgColor)
            for horizontal in [true, false] {
                g.beginPath()
                let (long, thin) = (size * 0.48, size * 0.06)
                if horizontal {
                    g.move(to: CGPoint(x: centre.x - long, y: centre.y)); g.addLine(to: CGPoint(x: centre.x, y: centre.y - thin))
                    g.addLine(to: CGPoint(x: centre.x + long, y: centre.y)); g.addLine(to: CGPoint(x: centre.x, y: centre.y + thin))
                } else {
                    g.move(to: CGPoint(x: centre.x, y: centre.y - long)); g.addLine(to: CGPoint(x: centre.x + thin, y: centre.y))
                    g.addLine(to: CGPoint(x: centre.x, y: centre.y + long)); g.addLine(to: CGPoint(x: centre.x - thin, y: centre.y))
                }
                g.closePath(); g.fillPath()
            }
        }
    }()

    /// A soft round puff, for spray and mist.
    static let puff: UIImage = {
        let size = 64.0
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format(opaque: false)).image { context in
            let centre = CGPoint(x: size / 2, y: size / 2)
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.45).cgColor,
                                               UIColor.white.withAlphaComponent(0).cgColor] as CFArray,
                                      locations: [0, 0.4, 1])!
            context.cgContext.drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: centre,
                                                 endRadius: size / 2, options: [])
        }
    }()

    // MARK: - Making them

    /// Vertical runs of `streak` over `base`, each wrapping from the bottom back to the top.
    private static func paintStreaks(seed: Int64, base: UInt32, baseAlpha: CGFloat, streak: UInt32, count: Int) -> UIImage {
        let size = CGSize(width: 128, height: 256)
        return UIGraphicsImageRenderer(size: size, format: format(opaque: false)).image { context in
            let g = context.cgContext
            var random = SeededRandom(seed)
            g.setFillColor(UIColor(hex: base).withAlphaComponent(baseAlpha).cgColor)
            g.fill(CGRect(origin: .zero, size: size))
            for _ in 0..<count {
                let x = random.next() * size.width, top = random.next() * size.height
                let length = 40 + random.next() * 150, width = 1.5 + random.next() * 4.5
                let alpha = 0.25 + random.next() * 0.6
                // Draw it again a tile up so the run carries on across the seam.
                for shift in [0, -size.height] {
                    let rect = CGRect(x: x - width / 2, y: top + shift, width: width, height: length)
                    let fade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                          colors: [UIColor(hex: streak).withAlphaComponent(0).cgColor,
                                                   UIColor(hex: streak).withAlphaComponent(alpha).cgColor,
                                                   UIColor(hex: streak).withAlphaComponent(0).cgColor] as CFArray,
                                          locations: [0, 0.35, 1])!
                    g.saveGState()
                    g.addPath(UIBezierPath(roundedRect: rect, cornerRadius: width / 2).cgPath)
                    g.clip()
                    g.drawLinearGradient(fade, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
                    g.restoreGState()
                }
            }
        }
    }

    private static func format(opaque: Bool) -> UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        return format
    }

    private static func rgb(_ hex: UInt32) -> [Double] {
        [Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255]
    }

    /// An image from a colour per pixel, as red, green, blue and alpha from 0 to 1.
    private static func pixels(width: Int, height: Int, _ colour: (Int, Int) -> [Double]) -> UIImage {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c = colour(x, y), i = (y * width + x) * 4
                for k in 0..<4 { bytes[i + k] = UInt8(max(0, min(255, (c[k] * 255).rounded()))) }
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        return UIImage(cgImage: image)
    }
}

/// A tiling cell pattern like light focused by ripples: bright where two cells meet.
private struct Caustics {
    static let shared = Caustics()

    let size = 256
    /// How bright the net is at each pixel, 0 to 1.
    let line: [Double]
    /// How high the surface stands at each pixel: cells bulge at their middles.
    let height: [Double]

    init() {
        var random = SeededRandom(2741)
        let cells = (0..<18).map { _ in SIMD2(Double(random.next()), Double(random.next())) }
        var line = [Double](repeating: 0, count: size * size), height = line
        for y in 0..<size {
            for x in 0..<size {
                let p = SIMD2(Double(x) + 0.5, Double(y) + 0.5) / Double(size)
                var nearest = 9.0, second = 9.0
                for cell in cells {
                    // The nearest copy of the cell across the tile's wrap.
                    var d = SIMD2(abs(p.x - cell.x), abs(p.y - cell.y))
                    d = SIMD2(min(d.x, 1 - d.x), min(d.y, 1 - d.y))
                    let distance = (d * d).sum().squareRoot()
                    if distance < nearest { second = nearest; nearest = distance } else if distance < second { second = distance }
                }
                let edge = second - nearest
                let i = y * size + x
                line[i] = max(0, 1 - edge / 0.03) * max(0, 1 - edge / 0.03)
                height[i] = 1 - min(nearest, 0.12) / 0.12
            }
        }
        self.line = line
        self.height = height
    }
}
