#if !canImport(UIKit)
import Foundation
import SceneKit
import Silica
import SilicaCairo

// The few UIKit and Core Graphics types the scene's painters and materials use, on Linux, where Silica draws and
// swift-scene takes colours and images as `SCNColorContents` and `SCNImageContents`. Each does only what the game asks
// of it, under the name the iOS code already uses, so those files build unchanged.

/// A colour, in sRGB components from 0 to 1, not premultiplied.
final class UIColor: SCNColorContents, @unchecked Sendable {

    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat
    let alpha: CGFloat

    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    convenience init(white: CGFloat, alpha: CGFloat) {
        self.init(red: white, green: white, blue: white, alpha: alpha)
    }

    static let white = UIColor(white: 1, alpha: 1)
    static let black = UIColor(white: 0, alpha: 1)
    static let clear = UIColor(white: 0, alpha: 0)

    func withAlphaComponent(_ alpha: CGFloat) -> UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    @discardableResult
    func getRed(_ red: inout CGFloat, green: inout CGFloat, blue: inout CGFloat, alpha: inout CGFloat) -> Bool {
        (red, green, blue, alpha) = (self.red, self.green, self.blue, self.alpha)
        return true
    }

    var cgColor: CGColor {
        Color(red: Double(red), green: Double(green), blue: Double(blue), alpha: Double(alpha))
    }

    var scnColorComponents: SIMD4<Float> {
        SIMD4(Float(red), Float(green), Float(blue), Float(alpha))
    }
}

/// An image, as the scene's materials take it: straight RGBA pixels, rows from the top.
final class UIImage: SCNImageContents, @unchecked Sendable {

    let cgImage: CGImage?

    init(cgImage: CGImage) {
        self.cgImage = cgImage
    }

    /// The pixels Silica drew, which it premultiplies.
    convenience init(_ image: Image) {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        image.data.withUnsafeBytes { source in
            for y in 0..<image.height {
                for x in 0..<image.width {
                    let from = y * image.bytesPerRow + x * 4, to = (y * image.width + x) * 4
                    let alpha = source[from + 3]
                    for k in 0..<3 {
                        let value = source[from + k]
                        pixels[to + k] = alpha == 0 ? 0 : UInt8(min(255, (Int(value) * 255 + Int(alpha) / 2) / Int(alpha)))
                    }
                    pixels[to + 3] = alpha
                }
            }
        }
        self.init(cgImage: ImageBuffer(width: image.width, height: image.height, format: .rgba8, pixels: pixels))
    }

    var size: CGSize {
        CGSize(width: cgImage?.width ?? 0, height: cgImage?.height ?? 0)
    }

    var scnImageBuffer: ImageBuffer? { cgImage }
}

/// A rounded rectangle's outline, for clipping.
struct UIBezierPath {

    let cgPath: CGPath

    init(roundedRect rect: CGRect, cornerRadius: CGFloat) {
        cgPath = Path(roundedRect: Rect(rect), cornerRadius: Double(cornerRadius))
    }
}

// MARK: - Drawing images

final class UIGraphicsImageRendererFormat {
    var scale: CGFloat = 1
    var opaque = false
}

struct UIGraphicsImageRendererContext {
    let cgContext: CGContext
}

/// Draws an image with Silica's Cairo backend, at the format's scale, with the origin at the top left as on iOS.
struct UIGraphicsImageRenderer {

    let size: CGSize
    let format: UIGraphicsImageRendererFormat

    init(size: CGSize, format: UIGraphicsImageRendererFormat) {
        self.size = size
        self.format = format
    }

    func image(_ draw: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        // The textures are painted before Cacao draws anything, so the backend may not be registered yet.
        SilicaBackend.registerIfNeeded(CairoBackend.self, name: "Cairo")
        guard let context = BitmapContext(width: Double(size.width), height: Double(size.height), scale: Double(format.scale)) else {
            fatalError("Silica could not make a \(size) bitmap")
        }
        context.scaleBy(x: Double(format.scale), y: Double(format.scale))
        draw(UIGraphicsImageRendererContext(cgContext: context))
        guard let image = context.makeImage() else { fatalError("Silica could not read back a \(size) bitmap") }
        return UIImage(image)
    }
}

// MARK: - Core Graphics

typealias CGContext = GraphicsContext
typealias CGColor = Color
typealias CGPath = Path
typealias CGGradient = Gradient
typealias CGImage = ImageBuffer
typealias CFArray = [CGColor]
typealias CFData = Data

struct CGColorSpace {
    static let sRGB = "sRGB"

    init?(name: String) {}
}

extension Gradient {

    /// Stops at `locations`, or spread evenly without them.
    init?(colorsSpace: CGColorSpace?, colors: [CGColor], locations: [CGFloat]?) {
        guard !colors.isEmpty else { return nil }
        let locations = locations ?? colors.indices.map { CGFloat($0) / CGFloat(max(1, colors.count - 1)) }
        self.init(stops: zip(colors, locations).map { Stop(color: $0, location: Double($1)) })
    }
}

/// Pixels for `CGImage(width:height:...)`.
final class CGDataProvider {

    let data: Data

    init?(data: CFData) {
        self.data = data
    }
}

struct CGBitmapInfo {
    let rawValue: UInt32
}

enum CGImageAlphaInfo: UInt32 {
    case noneSkipLast = 5
    case premultipliedLast = 1
    case last = 3
}

enum CGColorRenderingIntent {
    case defaultIntent
}

extension ImageBuffer {

    /// 8-bit RGBA or RGBX pixels, rows from the top: all `WaterTextures` makes.
    init?(width: Int, height: Int, bitsPerComponent: Int, bitsPerPixel: Int, bytesPerRow: Int, space: CGColorSpace,
          bitmapInfo: CGBitmapInfo, provider: CGDataProvider, decode: [CGFloat]?, shouldInterpolate: Bool,
          intent: CGColorRenderingIntent) {
        guard bitsPerComponent == 8, bitsPerPixel == 32, provider.data.count >= bytesPerRow * height else { return nil }
        var pixels = [UInt8](provider.data)
        if bitmapInfo.rawValue & 0x1F == CGImageAlphaInfo.noneSkipLast.rawValue {
            for y in 0..<height {
                for x in 0..<width { pixels[y * bytesPerRow + x * 4 + 3] = 255 }
            }
        }
        self.init(width: width, height: height, format: .rgba8, bytesPerRow: bytesPerRow, pixels: pixels)
    }
}

// Silica takes its own points and rectangles; these take Foundation's, as Core Graphics does. Silica's own win when
// both fit, so `.zero` stays unambiguous.

extension Point {
    init(_ point: CGPoint) { self.init(x: Double(point.x), y: Double(point.y)) }
}

extension Rect {
    init(_ rect: CGRect) {
        self.init(x: Double(rect.origin.x), y: Double(rect.origin.y), width: Double(rect.width), height: Double(rect.height))
    }
}

extension GraphicsContext {

    @_disfavoredOverload func move(to point: CGPoint) { move(to: Point(point)) }

    @_disfavoredOverload func addLine(to point: CGPoint) { addLine(to: Point(point)) }

    @_disfavoredOverload func addQuadCurve(to point: CGPoint, control: CGPoint) {
        addQuadCurve(to: Point(point), control: Point(control))
    }

    @_disfavoredOverload func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        addCurve(to: Point(point), control1: Point(control1), control2: Point(control2))
    }

    @_disfavoredOverload func addEllipse(in rect: CGRect) { addEllipse(in: Rect(rect)) }

    @_disfavoredOverload func addRect(_ rect: CGRect) { addRect(Rect(rect)) }

    @_disfavoredOverload func fill(_ rect: CGRect) { fill(Rect(rect)) }

    @_disfavoredOverload func stroke(_ rect: CGRect) { stroke(Rect(rect)) }

    @_disfavoredOverload func fillEllipse(in rect: CGRect) { fillEllipse(in: Rect(rect)) }

    @_disfavoredOverload func drawLinearGradient(_ gradient: Gradient, start: CGPoint, end: CGPoint, options: GradientOptions) {
        drawLinearGradient(gradient, start: Point(start), end: Point(end), options: options)
    }

    @_disfavoredOverload func drawRadialGradient(_ gradient: Gradient, startCenter: CGPoint, startRadius: CGFloat,
                                                 endCenter: CGPoint, endRadius: CGFloat, options: GradientOptions) {
        drawRadialGradient(gradient, startCenter: Point(startCenter), startRadius: Double(startRadius),
                           endCenter: Point(endCenter), endRadius: Double(endRadius), options: options)
    }
}
#endif
