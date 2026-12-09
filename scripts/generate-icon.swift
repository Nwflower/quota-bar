import AppKit
import CoreGraphics

let size = 1024

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else { fatalError("bitmap") }

NSGraphicsContext.saveGraphicsState()
guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("ctx") }
NSGraphicsContext.current = nsCtx
let ctx = nsCtx.cgContext
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)

let cs = CGColorSpaceCreateDeviceRGB()

// Standard macOS icon geometry: 824x824 rounded square inside 1024x1024 canvas
let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let cornerRadius: CGFloat = 185.0

func tileCGPath(in r: CGRect, radius: CGFloat) -> CGPath {
    NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).cgPath
}

let tilePath = tileCGPath(in: iconRect, radius: cornerRadius)

// 1. Subtle macOS ambient drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.36))
ctx.addPath(tilePath)
ctx.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 1.0))
ctx.fillPath()
ctx.restoreGState()

// 2. Clip to squircle and draw rich dark glass background gradient
ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()

let bgColors = [
    CGColor(red: 0.15, green: 0.17, blue: 0.27, alpha: 1.0),
    CGColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 1.0),
] as CFArray
let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0])!
ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

// Smooth radial top glow (startRadius = 0 so no hole artifact)
let glowColors = [
    CGColor(red: 0.35, green: 0.48, blue: 0.90, alpha: 0.22),
    CGColor(red: 0.15, green: 0.20, blue: 0.45, alpha: 0.0),
] as CFArray
let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 1.0])!
ctx.drawRadialGradient(
    glowGrad,
    startCenter: CGPoint(x: 512, y: 860), startRadius: 0,
    endCenter: CGPoint(x: 512, y: 760), endRadius: 560,
    options: [.drawsBeforeStartLocation]
)

// Subtle top specular sheen
let sheenColors = [
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.14),
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
] as CFArray
let sheenGrad = CGGradient(colorsSpace: cs, colors: sheenColors, locations: [0.0, 1.0])!
ctx.drawLinearGradient(sheenGrad, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 610), options: [])

// 3. Concentric AI Quota Progress Rings
let center = CGPoint(x: 512, y: 512)

struct RingSpec {
    let radius: CGFloat
    let lineWidth: CGFloat
    let fraction: CGFloat
    let startColor: (CGFloat, CGFloat, CGFloat)
    let endColor: (CGFloat, CGFloat, CGFloat)
    let trackColor: (CGFloat, CGFloat, CGFloat)
}

// 3 rings echoing the 3 AI providers in Quota Bar: ChatGPT (emerald), Claude (coral/amber), Gemini (sky/indigo)
let rings: [RingSpec] = [
    RingSpec(radius: 286, lineWidth: 52, fraction: 0.82,
             startColor: (0.14, 0.90, 0.70), endColor: (0.05, 0.68, 0.56),
             trackColor: (0.14, 0.90, 0.70)),
    RingSpec(radius: 210, lineWidth: 52, fraction: 0.68,
             startColor: (1.00, 0.62, 0.34), endColor: (0.90, 0.36, 0.24),
             trackColor: (1.00, 0.58, 0.32)),
    RingSpec(radius: 134, lineWidth: 52, fraction: 0.56,
             startColor: (0.32, 0.74, 1.00), endColor: (0.48, 0.44, 0.98),
             trackColor: (0.36, 0.66, 1.00)),
]

func drawRing(_ ring: RingSpec) {
    // Track
    ctx.saveGState()
    ctx.addArc(center: center, radius: ring.radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.setLineWidth(ring.lineWidth)
    ctx.setStrokeColor(CGColor(red: ring.trackColor.0, green: ring.trackColor.1, blue: ring.trackColor.2, alpha: 0.17))
    ctx.strokePath()
    ctx.restoreGState()

    // Progress arc starting at 12 o'clock clockwise
    let startAngle: CGFloat = .pi / 2
    let endAngle: CGFloat = startAngle - ring.fraction * 2 * .pi

    let arcPath = CGMutablePath()
    arcPath.addArc(center: center, radius: ring.radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)

    let stroked = arcPath.copy(strokingWithWidth: ring.lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10)

    // Soft colored outer glow
    ctx.saveGState()
    ctx.setShadow(
        offset: .zero,
        blur: 18,
        color: CGColor(red: ring.startColor.0, green: ring.startColor.1, blue: ring.startColor.2, alpha: 0.38)
    )
    ctx.addPath(stroked)
    ctx.setFillColor(CGColor(red: ring.startColor.0, green: ring.startColor.1, blue: ring.startColor.2, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Crisp gradient fill along the stroked arc
    ctx.saveGState()
    ctx.addPath(stroked)
    ctx.clip()
    let gradColors = [
        CGColor(red: ring.startColor.0, green: ring.startColor.1, blue: ring.startColor.2, alpha: 1.0),
        CGColor(red: ring.endColor.0, green: ring.endColor.1, blue: ring.endColor.2, alpha: 1.0),
    ] as CFArray
    let grad = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: center.x - ring.radius, y: center.y + ring.radius),
        end: CGPoint(x: center.x + ring.radius, y: center.y - ring.radius),
        options: []
    )
    ctx.restoreGState()
}

for ring in rings {
    drawRing(ring)
}

// 4. Center 4-point AI spark emblem
ctx.saveGState()
let sparkR: CGFloat = 60
let sparkInner: CGFloat = 16
let spark = CGMutablePath()
spark.move(to: CGPoint(x: center.x, y: center.y + sparkR))
spark.addQuadCurve(to: CGPoint(x: center.x + sparkR, y: center.y), control: CGPoint(x: center.x + sparkInner, y: center.y + sparkInner))
spark.addQuadCurve(to: CGPoint(x: center.x, y: center.y - sparkR), control: CGPoint(x: center.x + sparkInner, y: center.y - sparkInner))
spark.addQuadCurve(to: CGPoint(x: center.x - sparkR, y: center.y), control: CGPoint(x: center.x - sparkInner, y: center.y - sparkInner))
spark.addQuadCurve(to: CGPoint(x: center.x, y: center.y + sparkR), control: CGPoint(x: center.x - sparkInner, y: center.y + sparkInner))
spark.closeSubpath()

ctx.setShadow(offset: .zero, blur: 18, color: CGColor(red: 0.72, green: 0.86, blue: 1.0, alpha: 0.55))
ctx.addPath(spark)
ctx.setFillColor(CGColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 0.98))
ctx.fillPath()
ctx.restoreGState()

// 5. Crisp inner rim border (macOS glass edge)
ctx.saveGState()
let insetRect = iconRect.insetBy(dx: 2.5, dy: 2.5)
ctx.addPath(tileCGPath(in: insetRect, radius: cornerRadius - 2.5))
ctx.setLineWidth(4.0)
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.17))
ctx.strokePath()
ctx.restoreGState()

ctx.restoreGState() // end tile clip
NSGraphicsContext.restoreGraphicsState()

let outURL = URL(fileURLWithPath: CommandLine.arguments[1])
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
try png.write(to: outURL)
print("Wrote \(outURL.path)")
