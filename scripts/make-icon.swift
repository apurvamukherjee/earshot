// Draws Earshot's icon: a window at the front with sound leaving it, and a dimmer one in the next room.
//   swift scripts/make-icon.swift    writes Resources/AppIcon.icns and Resources/AppIcon.png
import AppKit

func gray(_ white: Double, _ alpha: Double = 1) -> CGColor { CGColor(gray: white, alpha: alpha) }
func rounded(_ rect: CGRect, _ radius: Double) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func draw(_ pixels: Int) throws -> Data {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let cg = NSGraphicsContext(bitmapImageRep: rep)?.cgContext,
          let tileGradient = CGGradient(colorsSpace: nil, colors: [gray(0.21), gray(0.09), gray(0.03)] as CFArray, locations: [0, 0.55, 1]),
          let windowGradient = CGGradient(colorsSpace: nil, colors: [gray(1), gray(0.80)] as CFArray, locations: [0, 1])
    else { throw CocoaError(.fileWriteUnknown) }
    cg.scaleBy(x: Double(pixels) / 1024, y: Double(pixels) / 1024)

    // The macOS grid: an 824 pt tile inside 1024, with room for the shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -12 * Double(pixels) / 1024), blur: 28 * Double(pixels) / 1024, color: gray(0, 0.45))
    cg.addPath(rounded(tile, 186)); cg.setFillColor(gray(0.05)); cg.fillPath()
    cg.restoreGState()
    cg.saveGState()
    cg.addPath(rounded(tile, 186)); cg.clip()
    cg.drawLinearGradient(tileGradient, start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])

    // The next room: the same window, further away.
    let back = CGRect(x: 392, y: 560, width: 250, height: 206)
    cg.addPath(rounded(back, 48)); cg.setFillColor(gray(1, 0.10)); cg.fillPath()
    cg.addPath(rounded(back, 48)); cg.setStrokeColor(gray(1, 0.22)); cg.setLineWidth(10); cg.strokePath()

    // In front, on the left, with its sound reaching out.
    let front = CGRect(x: 226, y: 300, width: 330, height: 330)
    let centre = CGPoint(x: front.maxX - 36, y: front.midY)
    cg.setLineCap(.round)
    for (radius, alpha) in [(118.0, 1.0), (206, 0.62), (294, 0.30)] {
        cg.addArc(center: centre, radius: radius, startAngle: -0.72, endAngle: 0.72, clockwise: false)
        cg.setStrokeColor(gray(1, alpha)); cg.setLineWidth(38); cg.strokePath()
    }
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -10 * Double(pixels) / 1024), blur: 40 * Double(pixels) / 1024, color: gray(0, 0.6))
    cg.addPath(rounded(front, 74)); cg.setFillColor(gray(0.9)); cg.fillPath()
    cg.restoreGState()
    cg.addPath(rounded(front, 74)); cg.clip()
    cg.drawLinearGradient(windowGradient, start: CGPoint(x: 0, y: front.maxY), end: CGPoint(x: 0, y: front.minY), options: [])
    for index in 0 ..< 3 {
        cg.addEllipse(in: CGRect(x: front.minX + 46 + Double(index) * 48, y: front.maxY - 76, width: 30, height: 30))
    }
    cg.setFillColor(gray(0.12, 0.8)); cg.fillPath()
    cg.restoreGState()
    guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    return png
}

let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Earshot-\(getpid()).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try draw(points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try draw(points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
let iconutil = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"])
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
try draw(512).write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))
print("wrote Resources/AppIcon.icns and Resources/AppIcon.png")
