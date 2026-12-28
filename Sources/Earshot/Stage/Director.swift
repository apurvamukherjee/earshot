import AppKit
import CoreAudio
import EarshotCore
import Observation

/// A playing app, as the menu shows it.
struct Source: Identifiable, Equatable {
    enum State: Equatable {
        case placed(Placement)
        case onCall
        case leftAlone
        case off
        case failed
    }

    let pid: pid_t
    let bundleID: String
    let name: String
    var state: State

    var id: pid_t { pid }

    var placement: Placement? {
        if case let .placed(placement) = state { placement } else { nil }
    }
}

/// Follows the windows of playing apps and moves their sound to match.
@MainActor @Observable
final class Director {
    static let shared = Director()

    enum Access { case unknown, granted, unheard }

    private(set) var sources: [Source] = []
    private(set) var screen = Screen()
    /// macOS has no public way to ask for the System Audio Recording permission's state, and without it a tap is silent.
    /// So Earshot listens first, and only replaces an app's sound once it has heard any.
    private(set) var access = Access.unknown
    /// How many pictures of the desktop are open. While there is one, it follows windows smoothly.
    @ObservationIgnored private var watchers = 0

    @ObservationIgnored private let playing = PlayingApps()
    @ObservationIgnored private let rack = VoiceRack()
    @ObservationIgnored private var preferences = Preferences.read()
    @ObservationIgnored private var voices: [pid_t: Voice] = [:]
    @ObservationIgnored private var failed: Set<pid_t> = []
    /// Apps that just stopped playing. Their voice stays a while, so pausing and resuming has no jump.
    @ObservationIgnored private var lingering: [pid_t: (app: PlayingApp, until: ContinuousClock.Instant)] = [:]
    @ObservationIgnored private var lastApps: [pid_t: PlayingApp] = [:]
    @ObservationIgnored private var listeningSince: ContinuousClock.Instant?
    @ObservationIgnored private var movedAt = ContinuousClock.now
    @ObservationIgnored private var refreshedAt = ContinuousClock.now
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var applying: Task<Void, Never>?
    @ObservationIgnored private var watches: [PropertyWatch] = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private static let linger = Duration.seconds(20)
    private static let hearingTimeout = Duration.seconds(5)

    private init() {}

    func start() {
        playing.changed = { [weak self] in self?.appsChanged() }
        watches = [PropertyWatch(kAudioHardwarePropertyDefaultOutputDevice, of: HAL.system) { [weak self] in self?.apply(fresh: true) }]
        observers = [
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Director.shared.apply(fresh: true) }
            },
            NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Director.shared.preferencesChanged() }
            },
        ]
        playing.start()
    }

    private func preferencesChanged() {
        let fresh = Preferences.read()
        guard fresh != preferences else { return }
        preferences = fresh
        apply()
    }

    private func appsChanged() {
        let now = ContinuousClock.now
        for (pid, app) in lastApps where playing.apps[pid] == nil && voices[pid] != nil {
            lingering[pid] = (app, now + Self.linger)
        }
        for pid in playing.apps.keys { lingering[pid] = nil }
        lastApps = playing.apps
        apply()
    }

    // MARK: - Voices

    private func moves(_ app: PlayingApp) -> Bool {
        preferences.enabled && !app.isOnCall && !preferences.leftAlone.contains(app.bundleID)
    }

    /// The apps that should have a voice, playing or just paused.
    private var movable: [PlayingApp] { (playing.apps.values + lingering.values.map(\.app)).filter(moves) }

    private func apply(fresh: Bool = false) {
        look()
        let previous = applying
        applying = Task {
            // One at a time, each from the newest state, so a burst of changes settles on the last one.
            await previous?.value
            var wanted: [pid_t: VoiceRack.Wanted] = [:]
            for app in movable {
                wanted[app.pid] = VoiceRack.Wanted(objects: app.objects, replaces: access == .granted, mix: mix(for: app.pid))
            }
            let result = await rack.apply(wanted, fresh: fresh)
            voices = result.voices
            failed = result.failed
            listeningSince = voices.values.contains { !$0.replaces } ? listeningSince ?? .now : nil
            look()
            follow()
        }
    }

    private func mix(for pid: pid_t) -> Mix {
        Mix(Placement(of: pid, in: screen.windows, desktop: screen.desktop), strength: preferences.strength)
    }

    // MARK: - Following windows

    private var isNeeded: Bool { playing.isActive || !voices.isEmpty || watchers > 0 }

    /// Runs only while an app plays or listens, or a picture of the desktop is open. macOS sends no notification when another app's window
    /// moves, short of the Accessibility permission, so this looks: often while something moves, rarely otherwise.
    private func follow() {
        guard following == nil, isNeeded else { return }
        following = Task {
            while isNeeded {
                look()
                listen()
                expire()
                if .now - refreshedAt > .seconds(1) {
                    refreshedAt = .now
                    playing.refresh()
                }
                let moving = NSEvent.pressedMouseButtons != 0 || .now - movedAt < .seconds(1)
                do { try await Task.sleep(for: .milliseconds(moving ? 33 : watchers > 0 ? 100 : 250)) } catch { break }
            }
            following = nil
        }
    }

    /// Every `true` is paired with a `false`: the menu can close after the settings window has opened.
    func watch(_ watched: Bool) {
        watchers += watched ? 1 : -1
        look()
        follow()
    }

    private func look() {
        let fresh = Screen.read()
        if fresh != screen {
            screen = fresh
            movedAt = .now
        }
        for (pid, voice) in voices where voice.replaces { voice.renderer.move(to: mix(for: pid)) }
        let listed = playing.apps.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }.map { app in
            Source(pid: app.pid, bundleID: app.bundleID, name: app.name, state: state(of: app))
        }
        if listed != sources { sources = listed }
    }

    private func state(of app: PlayingApp) -> Source.State {
        if !preferences.enabled { return .off }
        if app.isOnCall { return .onCall }
        if preferences.leftAlone.contains(app.bundleID) { return .leftAlone }
        if failed.contains(app.pid) { return .failed }
        return .placed(Placement(of: app.pid, in: screen.windows, desktop: screen.desktop))
    }

    /// Waits for the first sound, the proof that taking over an app won't silence it.
    private func listen() {
        guard access != .granted, let listeningSince else { return }
        if voices.values.contains(where: \.renderer.hasHeardSound) {
            access = .granted
            apply()
        } else if .now - listeningSince > Self.hearingTimeout, access != .unheard {
            access = .unheard
        }
    }

    private func expire() {
        let gone = lingering.filter { pid, entry in entry.until < .now || NSRunningApplication(processIdentifier: pid) == nil }
        guard !gone.isEmpty else { return }
        for pid in gone.keys { lingering[pid] = nil }
        apply()
    }
}
