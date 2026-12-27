import AppKit
import EarshotCore

/// The displays and the windows on them, front to back, in CG coordinates.
struct Screen: Equatable {
    var displays: [CGRect] = []
    var windows: [WindowFrame] = []

    var desktop: CGRect { displays.reduce(.null) { $0.union($1) } }

    private static let minimumSize = CGSize(width: 100, height: 50)

    /// Positions and owners only, which macOS gives without the Screen Recording permission.
    static func read() -> Screen {
        let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var isApp: [pid_t: Bool] = [:]
        let windows = rows.compactMap { row -> WindowFrame? in
            guard row[kCGWindowLayer as String] as? Int == 0, row[kCGWindowAlpha as String] as? Double ?? 1 > 0.1,
                  let pid = row[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width >= minimumSize.width, frame.height >= minimumSize.height else { return nil }
            // Menu-bar agents keep invisible windows over the whole screen; counted, they would cover everything.
            let app = isApp[pid] ?? (pid == getpid() || NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular)
            isApp[pid] = app
            return app ? WindowFrame(pid: pid, frame: frame) : nil
        }
        return Screen(displays: displayBounds(), windows: windows)
    }

    private static func displayBounds() -> [CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map(CGDisplayBounds)
    }
}
