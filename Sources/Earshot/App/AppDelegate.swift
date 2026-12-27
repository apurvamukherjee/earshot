import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var observer: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.registerDefaults()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = MenuBarMark.image()
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        statusItem = item
        dim()
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.dim() }
        }
        popover.behavior = .transient
        popover.delegate = self
        Director.shared.start()
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            SettingsWindow.show()
        }
    }

    /// Dimmed while Earshot is off, as the system dims a disabled menu extra.
    private func dim() { statusItem?.button?.appearsDisabled = !Preferences.read().enabled }

    @objc private func togglePanel() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem?.button else { return }
        Director.shared.watch(true)
        popover.contentViewController = NSHostingController(rootView: Panel { [weak self] in
            self?.popover.performClose(nil)
            SettingsWindow.show()
        })
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// Nothing draws or updates once the panel closes.
    func popoverDidClose(_ notification: Notification) {
        Director.shared.watch(false)
        popover.contentViewController = nil
    }
}
