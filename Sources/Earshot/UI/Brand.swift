import SwiftUI

/// Earshot's look: graphite and white like the Mac itself, a lowercase wordmark and a signature.
enum Brand {
    static let signatureInk = LinearGradient(colors: [.white, Color(white: 0.62)], startPoint: .leading, endPoint: .trailing)

    /// New York italic, the system serif, so there is no font to bundle.
    static func signature(_ size: CGFloat) -> Font { .system(size: size, weight: .medium, design: .serif).italic() }
    static func wordmark(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }

    /// From the bundle itself: the system's icon cache can lag a rebuild.
    @MainActor static var icon: NSImage { Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage }

    static let repository = URL(string: "https://github.com/apurvamukherjee/earshot")
}

/// Behind the sidebar: graphite lit softly from the top left. Nothing animates, so an open window costs no frames.
struct BrandBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            Color(white: 0.04)
        } else {
            LinearGradient(colors: [Color(white: 0.28), Color(white: 0.09), Color(white: 0.03)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct BrandHeader: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: Brand.icon).resizable().frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 0) {
                Text("earshot").font(Brand.wordmark(24)).tracking(-0.7).foregroundStyle(.white).fixedSize()
                Text("by Apurva").font(Brand.signature(14)).foregroundStyle(Brand.signatureInk).fixedSize()
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Earshot, by Apurva")
    }
}

/// The menu-bar mark: a window with sound leaving its right side, as a template image macOS tints.
enum MenuBarMark {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            let window = NSBezierPath(roundedRect: NSRect(x: 1.8, y: 4.6, width: 7.6, height: 8.8), xRadius: 2.2, yRadius: 2.2)
            window.lineWidth = 1.6
            window.stroke()
            for radius in [3.6, 6.8] {
                let wave = NSBezierPath()
                wave.appendArc(withCenter: NSPoint(x: 9.2, y: 9), radius: radius, startAngle: -42, endAngle: 42)
                wave.lineWidth = 1.6
                wave.lineCapStyle = .round
                wave.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Earshot"
        return image
    }
}
