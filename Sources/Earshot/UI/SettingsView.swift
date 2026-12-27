import EarshotCore
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, sound, apps, about

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .general: "switch.2"
        case .sound: "speaker.wave.2.fill"
        case .apps: "app.badge"
        case .about: "info"
        }
    }

    var blurb: String {
        switch self {
        case .general: "Sound comes from where its window is."
        case .sound: "How far sound moves, and how it fades."
        case .apps: "Apps that always play as they are."
        case .about: "A Mac app by Apurva."
        }
    }
}

struct SettingsView: View {
    @AppStorage("settingsPane") private var selection = SettingsPane.general

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 0) {
                BrandHeader().padding(.horizontal, 10)
                List(SettingsPane.allCases, selection: $selection) { pane in
                    Label { Text(pane.title).foregroundStyle(.white) } icon: { PaneIcon(pane: pane) }.tag(pane)
                }
                .scrollContentBackground(.hidden)
                .listStyle(.sidebar)
            }
            .padding(.top, 30)
            .background(BrandBackground().ignoresSafeArea())
            .environment(\.colorScheme, .dark)
            .navigationSplitViewColumnWidth(210)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(spacing: 0) {
                if selection != .about { PaneHeader(pane: selection) }
                Group {
                    switch selection {
                    case .general: GeneralPane()
                    case .sound: SoundPane()
                    case .apps: AppsPane()
                    case .about: AboutPane()
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            }
            .frame(minWidth: 480)
            .navigationTitle(selection.title)
        }
        .frame(minWidth: 700, minHeight: 520)
    }
}

private struct PaneHeader: View {
    let pane: SettingsPane

    var body: some View {
        HStack(spacing: 12) {
            PaneIcon(pane: pane, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(pane.title).font(.title2.bold())
                Text(pane.blurb).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
    }
}

/// A symbol on a rounded square, as System Settings draws them.
private struct PaneIcon: View {
    let pane: SettingsPane
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: pane.symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [Color(white: 0.36), Color(white: 0.14)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            )
    }
}

private struct GeneralPane: View {
    @AppStorage(Preferences.Key.enabled) private var enabled = true
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    private let director = Director.shared

    var body: some View {
        Form {
            Section {
                StageView(screen: director.screen, sources: director.sources).frame(height: 190)
            }
            .onAppear { director.watch(true) }
            .onDisappear { director.watch(false) }
            Section {
                Toggle(isOn: $enabled) {
                    Text("Move sound with its window")
                    Text("Drag a window left and it plays from the left. Cover it and it plays from the next room.")
                }
                Toggle("Open at login", isOn: $openAtLogin).onChange(of: openAtLogin) { _, open in setOpenAtLogin(open) }
            }
            Section("Permission") {
                if director.access == .unheard {
                    AccessNotice()
                } else {
                    LabeledContent {
                        Text(director.access == .granted ? "Allowed" : "Play something to check").foregroundStyle(.secondary)
                    } label: {
                        Text("System Audio Recording")
                        Text("Lets Earshot play an app's sound from another place. Nothing is recorded, saved or sent.")
                    }
                }
            }
        }
    }

    private func setOpenAtLogin(_ open: Bool) {
        do {
            if open { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Log.app.error("open at login: \(error.localizedDescription, privacy: .public)")
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct SoundPane: View {
    @AppStorage(Preferences.Key.width) private var width = 0.8
    @AppStorage(Preferences.Key.room) private var room = 0.7

    var body: some View {
        Form {
            Section {
                Slider(value: $width, in: 0 ... 1) {
                    Text("Left and right")
                    Text("How far a window at the edge of the screen moves its sound.")
                } minimumValueLabel: { Text("Off") } maximumValueLabel: { Text("One ear") }
                Slider(value: $room, in: 0 ... 1) {
                    Text("Next room")
                    Text("How soft and muffled a covered window gets.")
                } minimumValueLabel: { Text("Off") } maximumValueLabel: { Text("Far") }
            } footer: {
                Text("Hidden and minimised apps, and those on another Space, count as covered.").foregroundStyle(.secondary)
            }
        }
    }
}

private struct AppsPane: View {
    @State private var ids = Preferences.read().leftAlone.sorted()

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Button("Add…", action: add)
                } label: {
                    Text("Leave these apps alone")
                    if ids.isEmpty { Text("None") }
                }
                ForEach(ids, id: \.self) { id in
                    LabeledContent(name(of: id)) { Button("Remove") { set(id, leftAlone: false) } }
                }
            } footer: {
                Text("Any app that is using the microphone is left alone too, so calls stay clear.").foregroundStyle(.secondary)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            ids = Preferences.read().leftAlone.sorted()
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        for id in panel.urls.compactMap({ Bundle(url: $0)?.bundleIdentifier }) { set(id, leftAlone: true) }
    }

    private func set(_ id: String, leftAlone: Bool) { Preferences.setLeftAlone(id, leftAlone) }

    private func name(of id: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { FileManager.default.displayName(atPath: $0.path) } ?? id
    }
}

private struct AboutPane: View {
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(nsImage: Brand.icon).resizable().frame(width: 132, height: 132)
            VStack(spacing: 2) {
                Text("earshot").font(Brand.wordmark(50)).tracking(-1.8)
                Text("by Apurva").font(Brand.signature(21)).foregroundStyle(.secondary)
            }
            Text("Version \(version)").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            if let repository = Brand.repository { Link("GitHub", destination: repository).buttonStyle(.bordered).controlSize(.large) }
            Spacer()
            Text("MIT License · © 2026 Apurva Mukherjee").font(.caption).foregroundStyle(.tertiary).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
    }
}
