import EarshotCore
import SwiftUI

/// What the menu-bar mark opens.
struct Panel: View {
    let openSettings: () -> Void

    @AppStorage(Preferences.Key.enabled) private var enabled = true
    private let director = Director.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("earshot").font(Brand.wordmark(17)).tracking(-0.4)
                Spacer()
                Toggle("Earshot", isOn: $enabled).toggleStyle(.switch).labelsHidden().controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            StageView(screen: director.screen, sources: director.sources)
                .frame(height: 178)
                .padding(.horizontal, 16)
                .opacity(enabled ? 1 : 0.45)

            VStack(spacing: 2) {
                if enabled, director.access == .unheard { AccessNotice() }
                if director.sources.isEmpty {
                    Text("Play something and its window appears here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                ForEach(director.sources) { SourceRow(source: $0) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)

            Divider()
            HStack {
                Button("Settings…", action: openSettings).keyboardShortcut(",")
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: 320)
    }
}

private struct SourceRow: View {
    let source: Source

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(pid: source.pid, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(source.name).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let placement = source.placement { PanMeter(placement: placement).accessibilityHidden(true) }
            if source.state != .onCall, source.state != .off {
                Toggle("Move \(source.name)'s sound", isOn: Binding(
                    get: { source.state != .leftAlone },
                    set: { Preferences.setLeftAlone(source.bundleID, !$0) }
                ))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help("Move \(source.name)'s sound with its window")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
    }

    private var detail: String {
        switch source.state {
        case let .placed(placement): placement.phrase
        case .onCall: "On a call, left as it is"
        case .leftAlone: "Left as it is"
        case .off: "Earshot is off"
        case .failed: "Couldn't be moved, playing as usual"
        }
    }
}

/// Left to right along the line; smaller and fainter further back.
private struct PanMeter: View {
    let placement: Placement

    var body: some View {
        let width = 54.0
        ZStack {
            Capsule().fill(.quaternary).frame(width: width, height: 3)
            Circle()
                .fill(Color.accentColor)
                .frame(width: 10, height: 10)
                .scaleEffect(1 - 0.4 * placement.depth)
                .opacity(1 - 0.55 * placement.depth)
                .offset(x: placement.pan * (width - 10) / 2)
        }
        .frame(width: width)
    }
}

/// Shown when a playing app has stayed silent to Earshot, which is what a missing permission looks like.
struct AccessNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Earshot can't hear anything yet", systemImage: "ear.trianglebadge.exclamationmark").font(.callout.weight(.medium))
            Text("If something is playing, allow Earshot under System Audio Recording Only. Until then every app plays as usual.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Privacy Settings…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.horizontal, 6)
        .padding(.bottom, 4)
    }
}
