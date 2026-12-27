import EarshotCore
import SwiftUI

/// The desktop in miniature: every window where it really is, with the playing ones lit and sounding.
struct StageView: View {
    let screen: Screen
    let sources: [Source]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let desktop = screen.desktop
            let scale = desktop.isNull ? 0 : min(proxy.size.width / desktop.width, proxy.size.height / desktop.height)
            let origin = CGPoint(
                x: (proxy.size.width - desktop.width * scale) / 2 - desktop.minX * scale,
                y: (proxy.size.height - desktop.height * scale) / 2 - desktop.minY * scale
            )
            let map = { (rect: CGRect) in
                CGRect(x: origin.x + rect.minX * scale, y: origin.y + rect.minY * scale,
                       width: rect.width * scale, height: rect.height * scale)
            }
            if scale > 0 {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(screen.displays.enumerated()), id: \.offset) { _, display in
                        box(map(display), radius: 9).fill(.quaternary.opacity(0.6))
                        box(map(display), radius: 9).stroke(.separator)
                    }
                    ForEach(Array(screen.windows.enumerated().reversed()), id: \.offset) { index, window in
                        let source = source(at: index)
                        WindowShape(source: source, size: map(window.frame).size)
                            .offset(x: map(window.frame).minX, y: map(window.frame).minY)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(reduceMotion ? nil : .smooth(duration: 0.15), value: screen)
        .accessibilityElement()
        .accessibilityLabel("Where sound comes from")
        .accessibilityValue(sources.map { "\($0.name): \($0.placement?.phrase ?? "not moved")" }.joined(separator: ", "))
    }

    private func box(_ rect: CGRect, radius: CGFloat) -> some Shape {
        RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
    }

    /// Only an app's front window is where it is heard from.
    private func source(at index: Int) -> Source? {
        let pid = screen.windows[index].pid
        guard screen.windows.firstIndex(where: { $0.pid == pid }) == index else { return nil }
        return sources.first { $0.pid == pid }
    }
}

private struct WindowShape: View {
    let source: Source?
    let size: CGSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        let near = 1 - (source?.placement?.depth ?? 0)
        shape
            .fill(Color(nsColor: .windowBackgroundColor))
            .overlay { if source?.placement != nil { shape.fill(Color.accentColor.opacity(0.10 + 0.22 * near)) } }
            .overlay {
                if source?.placement != nil {
                    shape.strokeBorder(Color.accentColor.opacity(0.35 + 0.65 * near), lineWidth: 1.5)
                } else {
                    shape.strokeBorder(.separator)
                }
            }
            .overlay {
                if let source { AppIcon(pid: source.pid, size: min(28, size.height * 0.6)).opacity(0.45 + 0.55 * near) }
            }
            .frame(width: size.width, height: size.height)
            .shadow(color: .black.opacity(0.18), radius: 2.5, y: 1)
    }
}

struct AppIcon: View {
    let pid: pid_t
    let size: CGFloat

    var body: some View {
        if let icon = NSRunningApplication(processIdentifier: pid)?.icon {
            Image(nsImage: icon).resizable().frame(width: size, height: size).accessibilityHidden(true)
        }
    }
}
