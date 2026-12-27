import CoreGraphics

/// A window on screen, in CG coordinates (top-left origin).
public struct WindowFrame: Equatable, Sendable {
    public var pid: Int32
    public var frame: CGRect

    public init(pid: Int32, frame: CGRect) {
        self.pid = pid
        self.frame = frame
    }
}

/// Where a sound sits: `pan` from -1 (left) to 1 (right), `depth` from 0 (in front) to 1 (the next room).
public struct Placement: Equatable, Sendable {
    public var pan: Double
    public var depth: Double

    /// Where an app with no window on screen plays from: hidden, minimised or on another Space.
    public static let outOfSight = Placement(pan: 0, depth: 1)

    /// A window peeking out from behind another still counts as in front, and one nearly covered as behind,
    /// so a few pixels of overlap never change the sound.
    private static let clearBelow = 0.15
    private static let behindAbove = 0.85

    public init(pan: Double, depth: Double) {
        self.pan = pan
        self.depth = depth
    }

    /// `windows` is every window on screen, front to back. An app is heard from its front window.
    public init(of pid: Int32, in windows: [WindowFrame], desktop: CGRect) {
        guard desktop.width > 0, let index = windows.firstIndex(where: { $0.pid == pid }) else {
            self = .outOfSight
            return
        }
        let frame = windows[index].frame
        let covered = Self.covered(frame, by: windows[..<index].map(\.frame), desktop: desktop)
        pan = min(1, max(-1, (frame.midX - desktop.minX) / desktop.width * 2 - 1))
        depth = min(1, max(0, (covered - Self.clearBelow) / (Self.behindAbove - Self.clearBelow)))
    }

    /// The share of `frame`'s visible area that `others` hide, sampled on a grid: exact enough to hear,
    /// and indifferent to how the covering windows overlap each other.
    static func covered(_ frame: CGRect, by others: [CGRect], desktop: CGRect) -> Double {
        let visible = frame.intersection(desktop)
        let blockers = others.filter { $0.intersects(visible) }
        guard !visible.isEmpty else { return 1 }
        guard !blockers.isEmpty else { return 0 }
        let side = 24
        var hidden = 0
        for row in 0 ..< side {
            for column in 0 ..< side {
                let point = CGPoint(
                    x: visible.minX + (Double(column) + 0.5) / Double(side) * visible.width,
                    y: visible.minY + (Double(row) + 0.5) / Double(side) * visible.height
                )
                if blockers.contains(where: { $0.contains(point) }) { hidden += 1 }
            }
        }
        return Double(hidden) / Double(side * side)
    }

    /// What the menu says about it, such as "Left, next room".
    public var phrase: String {
        let side = switch pan {
        case ..<(-0.55): "Left"
        case ..<(-0.12): "Slightly left"
        case ...0.12: "Centre"
        case ...0.55: "Slightly right"
        default: "Right"
        }
        return switch depth {
        case ..<0.05: side
        case ..<0.95: "\(side), partly covered"
        default: self == .outOfSight ? "Next room" : "\(side), next room"
        }
    }
}
