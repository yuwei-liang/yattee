// Draws the app icon artwork (a jade disc with a play-shaped hole) at every size
// the asset catalog needs. Run from the repo root: swift scripts/make-jade-icon.swift
// iOS and macOS icons come from Yattee2.icon, whose jade.svg has the same shape.
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int) -> CGColor {
    CGColor(colorSpace: space, components: [16, 8, 0].map { CGFloat(hex >> $0 & 255) / 255 } + [1])!
}
let ground = CGGradient(colorsSpace: space, colors: [color(0x173B33), color(0x0B211D)] as CFArray, locations: [0, 1])!
let jade = CGGradient(colorsSpace: space, colors: [color(0xCCF5DB), color(0x38A87A)] as CFArray, locations: [0, 1])!

/// The disc with the hole, `d` across, centered on `c`. Same numbers as jade.svg (disc radius 348).
func disc(_ g: CGContext, _ c: CGPoint, _ d: CGFloat) {
    let k = d / 696
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: c.x + (x - 512) * k, y: c.y - (y - 512) * k) }
    let path = CGMutablePath()
    path.addEllipse(in: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d))
    path.move(to: p(434, 512))
    path.addArc(tangent1End: p(434, 354), tangent2End: p(690, 512), radius: 26 * k)
    path.addArc(tangent1End: p(690, 512), tangent2End: p(434, 670), radius: 26 * k)
    path.addArc(tangent1End: p(434, 670), tangent2End: p(434, 512), radius: 26 * k)
    path.closeSubpath()
    g.saveGState()
    g.addPath(path)
    g.clip(using: .evenOdd)
    g.drawLinearGradient(jade, start: p(266, 266), end: p(758, 758), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    g.restoreGState()
}

func write(_ path: String, _ w: Int, _ h: Int, opaque: Bool = true, _ draw: (CGContext, CGFloat, CGFloat) -> Void) {
    let info = opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast
    let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info.rawValue)!
    if opaque { g.drawLinearGradient(ground, start: CGPoint(x: 0, y: h), end: .zero, options: []) }
    draw(g, CGFloat(w), CGFloat(h))
    let png = NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: path))
}

let assets = "Yattee/Assets.xcassets/"
for (suffix, side) in [("", 400), ("@2x", 600), ("@3x", 900)] {
    write(assets + "AppIconPreview.imageset/AppIconPreview\(suffix).png", side, side) { g, w, h in
        disc(g, CGPoint(x: w / 2, y: h / 2), w * 0.68)
    }
}

let tv = assets + "Yattee2.brandassets/"
for (stack, file, w, h) in [("App Icon", "tvOS-Small@1x", 400, 240), ("App Icon", "tvOS-Small@2x", 800, 480),
                            ("App Icon - App Store", "tvOS-AppStore-1280x768", 1280, 768)] {
    func layer(_ name: String) -> String { tv + "\(stack).imagestack/\(name).imagestacklayer/Content.imageset/\(file).png" }
    write(layer("Back"), w, h) { _, _, _ in }
    write(layer("Front"), w, h, opaque: false) { g, w, h in disc(g, CGPoint(x: w / 2, y: h / 2), h * 0.68) }
}

for (path, w, h) in [("Top Shelf Image.imageset/TopShelf", 1920, 720), ("Top Shelf Image Wide.imageset/TopShelf-Wide", 2320, 720)] {
    for scale in [1, 2] {
        write(tv + path + (scale == 2 ? "@2x.png" : ".png"), w * scale, h * scale) { g, w, h in
            let font = NSFont(name: "PingFangSC-Semibold", size: h * 0.2)!
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: "A玮TV", attributes: [.font: font, .foregroundColor: NSColor(cgColor: color(0xD6F2DF))!]))
            let text = CTLineGetTypographicBounds(line, nil, nil, nil), d = h * 0.46, gap = h * 0.12
            let x = (w - d - gap - text) / 2
            disc(g, CGPoint(x: x + d / 2, y: h / 2), d)
            g.textPosition = CGPoint(x: x + d + gap, y: h / 2 - font.capHeight / 2)
            CTLineDraw(line, g)
        }
    }
}
