import AppKit
import CoreAudio

/// An app that is sending sound to the speakers right now.
struct PlayingApp: Equatable {
    let pid: pid_t
    let bundleID: String
    let name: String
    /// Its processes that play. A browser plays from helpers, never from the process that owns its windows.
    var objects: Set<AudioObjectID>
    /// Listening to the microphone as well: a call, which Earshot must leave to the app's own echo cancellation.
    var isOnCall: Bool
}

/// Watches Core Audio's process list and says which apps play.
///
/// macOS announces when a process starts or stops using audio at all, but not when one that already plays opens the
/// microphone, as a browser does on joining a call. So the director also calls `refresh` while something plays.
@MainActor
final class PlayingApps {
    private(set) var apps: [pid_t: PlayingApp] = [:]
    /// Whether any app plays or listens. One that only listens may start to play without macOS announcing it.
    private(set) var isActive = false
    var changed: (() -> Void)?

    private var listWatch: PropertyWatch?
    private var processWatches: [AudioObjectID: PropertyWatch] = [:]

    func start() {
        listWatch = PropertyWatch(kAudioHardwarePropertyProcessObjectList, of: HAL.system) { [weak self] in self?.listChanged() }
        listChanged()
    }

    private func listChanged() {
        let objects = Set(HAL.objects(kAudioHardwarePropertyProcessObjectList, of: HAL.system))
        processWatches = processWatches.filter { objects.contains($0.key) }
        for object in objects where processWatches[object] == nil {
            processWatches[object] = PropertyWatch(kAudioProcessPropertyIsRunning, of: object) { [weak self] in self?.refresh() }
        }
        refresh()
    }

    func refresh() {
        var fresh: [pid_t: PlayingApp] = [:]
        var listening: Set<pid_t> = []
        for object in processWatches.keys {
            let plays = HAL.flag(kAudioProcessPropertyIsRunningOutput, of: object)
            let listens = HAL.flag(kAudioProcessPropertyIsRunningInput, of: object)
            guard plays || listens,
                  let pid = HAL.value(kAudioProcessPropertyPID, of: object, default: pid_t(0)), pid != getpid(),
                  let app = Self.owner(of: pid), let bundleID = app.bundleIdentifier else { continue }
            if listens { listening.insert(app.processIdentifier) }
            guard plays else { continue }
            fresh[app.processIdentifier, default: PlayingApp(
                pid: app.processIdentifier, bundleID: bundleID, name: app.localizedName ?? bundleID, objects: [], isOnCall: false
            )].objects.insert(object)
        }
        for pid in listening { fresh[pid]?.isOnCall = true }
        let active = !fresh.isEmpty || !listening.isEmpty
        guard fresh != apps || active != isActive else { return }
        apps = fresh
        isActive = active
        changed?()
    }

    /// The app with the windows behind a playing process: itself, or the app macOS holds responsible for it.
    /// `nil` for the system's own sounds and for background agents, which have no window to be heard from.
    private static func owner(of pid: pid_t) -> NSRunningApplication? {
        for candidate in [pid, Responsibility.pid(for: pid)] {
            if let app = NSRunningApplication(processIdentifier: candidate), app.activationPolicy == .regular { return app }
        }
        return nil
    }
}

/// Which app macOS holds responsible for a helper process, as Activity Monitor shows it. Safari's sound comes from a
/// WebKit process launched by the system, so its parent process says nothing. The call has no public header; it is
/// looked up at run time so a macOS without it only loses helpers.
private enum Responsibility {
    private typealias Lookup = @convention(c) (pid_t) -> pid_t
    private static let lookup: Lookup? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else {
            Log.audio.error("responsible-process lookup is unavailable")
            return nil
        }
        return unsafeBitCast(symbol, to: Lookup.self)
    }()

    static func pid(for pid: pid_t) -> pid_t { lookup?(pid) ?? pid }
}
