// Draws the app icon and the README banner. To change them, edit this file and run:
//   swift Assets/draw.swift
//   iconutil -c icns .build/Fuel.iconset -o Assets/Fuel.icns
import AppKit
import CoreImage

// The icon is the middle 1024 of a wide drawing, the banner is all of it. Drawn at twice the size.
let canvas = CGRect(x: -806, y: 0, width: 2636, height: 1024), k = CGFloat(2)
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, alpha])!
}
func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}
func layer(_ draw: (CGContext) -> Void) -> CGImage {
    let context = CGContext(data: nil, width: Int(canvas.width * k), height: Int(canvas.height * k), bitsPerComponent: 16, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: -canvas.minX * k, y: canvas.height * k); context.scaleBy(x: k, y: -k)  // y goes down
    draw(context)
    return context.makeImage()!
}
extension CGContext {
    func put(_ image: CGImage) {
        saveGState()
        translateBy(x: 0, y: canvas.height); scaleBy(x: 1, y: -1)
        draw(image, in: canvas)
        restoreGState()
    }
    func linear(_ gradient: CGGradient, _ start: CGPoint, _ end: CGPoint) {
        drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func radial(_ gradient: CGGradient, _ center: CGPoint, _ start: CGFloat, _ end: CGFloat) {
        drawRadialGradient(gradient, startCenter: center, startRadius: start, endCenter: center, endRadius: end,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}
let ci = CIContext(options: [.workingColorSpace: space])
func blurred(_ image: CGImage, _ radius: CGFloat) -> CGImage {
    let input = CIImage(cgImage: image)
    return ci.createCGImage(input.clampedToExtent().applyingGaussianBlur(sigma: radius * k).cropped(to: input.extent), from: input.extent, format: .RGBA16, colorSpace: space)!
}

let middle = CGPoint(x: 512, y: 512)

// Corners like other Mac icons.
let shape: CGPath = {
    let r = 185.4, w = 824.0, o = 100.0, path = CGMutablePath()
    let v = [1.528665, 1.08849296, 0.86840694, 0.63149379, 0.07491139, 0.16905956, 0.37282383].map { $0 * r }
    func p(_ x: Double, _ y: Double, _ q: Int) -> CGPoint {
        [CGPoint(x: o + w - x, y: o + y), CGPoint(x: o + w - y, y: o + w - x), CGPoint(x: o + x, y: o + w - y), CGPoint(x: o + y, y: o + x)][q]
    }
    for q in 0..<4 {
        q == 0 ? path.move(to: p(v[0], 0, q)) : path.addLine(to: p(v[0], 0, q))
        path.addCurve(to: p(v[3], v[4], q), control1: p(v[1], 0, q), control2: p(v[2], 0, q))
        path.addCurve(to: p(v[4], v[3], q), control1: p(v[6], v[5], q), control2: p(v[5], v[6], q))
        path.addCurve(to: p(0, v[0], q), control1: p(0, v[2], q), control2: p(0, v[1], q))
    }
    path.closeSubpath()
    return path
}()

// Orange with curves that catch the light at their edge and fade inwards, a light spot and a deeper one.
func background(_ curves: [(center: CGPoint, radius: CGFloat, depth: CGFloat)], light: CGPoint, deep: CGPoint, reach: CGFloat) -> CGImage {
    layer { c in
        c.linear(gradient([(0, color(0xF55F2B)), (0.5, color(0xF87440)), (1, color(0xF25A26))]), CGPoint(x: 100, y: 100), CGPoint(x: 924, y: 924))
        for (center, radius, depth) in curves {
            c.saveGState()
            c.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)); c.clip()
            c.radial(gradient([(0, color(0xFFC09A, 0)), (0.45, color(0xFFB388, 0.256)), (0.985, color(0xFFCDAA, 0.80)), (1, color(0xFFE6D3, 0.92))]), center, radius - depth, radius)
            c.restoreGState()
        }
        c.radial(gradient([(0, color(0xFFE2CC, 0.55)), (1, color(0xFFE2CC, 0))]), light, 0, reach)
        c.radial(gradient([(0, color(0xF04A14, 0.40)), (1, color(0xF04A14, 0))]), deep, 0, reach * 1.075)
    }
}

let glass = CGRect(x: 512 - 304, y: 512 - 304, width: 608, height: 608)
let bolt: CGPath = {
    // Corners in order, each with how round it is.
    let corners: [(CGFloat, CGFloat, CGFloat)] = [(586, 236, 22), (346, 566, 20), (478, 574, 17), (452, 800, 23), (690, 462, 20), (556, 456, 17)]
    let points = corners.map { CGPoint(x: $0.0, y: $0.1) }, path = CGMutablePath()
    path.move(to: CGPoint(x: (points[5].x + points[0].x) / 2, y: (points[5].y + points[0].y) / 2))
    for i in 0..<6 { path.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % 6], radius: corners[i].2) }
    path.closeSubpath()
    let box = path.boundingBoxOfPath, scale = 384 / box.height
    var fit = CGAffineTransform(translationX: 512, y: 514).scaledBy(x: scale, y: scale).translatedBy(x: -box.midX, y: -box.midY)
    return path.copy(using: &fit)!
}()

func picture(on background: CGImage) -> CGImage {
    layer { c in
        c.put(background)

        // The glass: a soft shadow, the blurred background, then light that's strongest at the rim.
        let shadow = layer { s in s.setFillColor(color(0xB23A0C, 0.42)); s.fillEllipse(in: glass.offsetBy(dx: 0, dy: 16).insetBy(dx: 6, dy: 6)) }
        c.put(blurred(shadow, 26))
        c.saveGState()
        c.addEllipse(in: glass); c.clip()
        c.put(blurred(background, 34))
        c.linear(gradient([(0, color(0xFFF3EA, 0.42)), (1, color(0xFFF6EF, 0.66))]), CGPoint(x: 440, y: 208), CGPoint(x: 580, y: 816))
        c.radial(gradient([(0, color(0xFFFFFF, 0)), (0.55, color(0xFFFFFF, 0.06)), (0.86, color(0xFFFFFF, 0.34)), (1, color(0xFFFFFF, 0.62))]), middle, 0, 304)
        c.radial(gradient([(0, color(0xFF8A55, 0.50)), (1, color(0xFF8A55, 0))]), CGPoint(x: 560, y: 540), 0, 230)
        c.restoreGState()
        let rim = layer { r in r.setStrokeColor(color(0xFFFFFF, 0.60)); r.setLineWidth(4); r.strokeEllipse(in: glass.insetBy(dx: 3, dy: 3)) }
        c.put(blurred(rim, 2.2))

        // The bolt: a soft shadow, dark metal, and a thin light edge.
        let boltShadow = layer { s in s.translateBy(x: 0, y: 14); s.addPath(bolt); s.setFillColor(color(0x7A2404, 0.42)); s.fillPath() }
        c.put(blurred(boltShadow, 18))
        c.saveGState()
        c.addPath(bolt); c.clip()
        c.linear(gradient([(0, color(0x55504E)), (0.45, color(0x2B2726)), (1, color(0x0B0908))]), CGPoint(x: 512, y: 322), CGPoint(x: 512, y: 706))
        c.restoreGState()
        let edge = layer { e in
            e.addPath(bolt); e.clip()
            e.addPath(bolt); e.setLineWidth(10); e.replacePathWithStrokedPath(); e.clip()
            e.linear(gradient([(0, color(0xFFFFFF, 0.34)), (0.5, color(0xFFFFFF, 0.13)), (1, color(0xFFFFFF, 0.10))]), CGPoint(x: 470, y: 300), CGPoint(x: 540, y: 726))
        }
        c.saveGState(); c.addPath(bolt); c.clip(); c.put(blurred(edge, 2.4)); c.restoreGState()
    }
}

let icon = layer { c in
    c.addPath(shape); c.clip()
    c.put(picture(on: background([(CGPoint(x: 60, y: 1010), 850, 500), (CGPoint(x: 300, y: 1330), 690, 400)],
                                 light: CGPoint(x: 190, y: 190), deep: CGPoint(x: 900, y: 300), reach: 400)))
}
let banner = layer { c in
    c.addPath(CGPath(roundedRect: canvas.insetBy(dx: 0, dy: 100), cornerWidth: 58, cornerHeight: 58, transform: nil)); c.clip()
    c.put(picture(on: background([(CGPoint(x: 1500, y: 2480), 2200, 900), (CGPoint(x: -250, y: 2330), 1760, 700)],
                                 light: CGPoint(x: -420, y: 120), deep: CGPoint(x: 1250, y: 200), reach: 900)))
}

func save(_ image: CGImage, _ part: CGRect, _ pixels: (Int, Int), _ path: String) {
    let context = CGContext(data: nil, width: pixels.0, height: pixels.1, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(image.cropping(to: part.offsetBy(dx: -canvas.minX, dy: 0).applying(CGAffineTransform(scaleX: k, y: k)))!, in: CGRect(x: 0, y: 0, width: pixels.0, height: pixels.1))
    try! NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(filePath: path))
}
try! FileManager.default.createDirectory(atPath: ".build/Fuel.iconset", withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        save(icon, CGRect(x: 0, y: 0, width: 1024, height: 1024), (points * scale, points * scale),
             ".build/Fuel.iconset/icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png")
    }
}
save(banner, canvas.insetBy(dx: 0, dy: 100), (2560, 800), "Assets/banner.png")
