import EarshotCore
import Foundation

/// Every preference, read from `UserDefaults` in one go.
struct Preferences: Equatable {
    enum Key {
        static let enabled = "enabled"
        static let width = "width"
        static let room = "room"
        static let leftAlone = "leftAlone"
    }

    var enabled: Bool
    var strength: Strength
    /// Bundle ids of apps whose sound is never touched.
    var leftAlone: Set<String>

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [Key.enabled: true, Key.width: 0.8, Key.room: 0.7, Key.leftAlone: [String]()])
    }

    static func read() -> Preferences {
        let store = UserDefaults.standard
        return Preferences(
            enabled: store.bool(forKey: Key.enabled),
            strength: Strength(width: store.double(forKey: Key.width), room: store.double(forKey: Key.room)),
            leftAlone: Set(store.stringArray(forKey: Key.leftAlone) ?? [])
        )
    }

    static func setLeftAlone(_ bundleID: String, _ leftAlone: Bool) {
        var ids = Preferences.read().leftAlone
        if leftAlone { ids.insert(bundleID) } else { ids.remove(bundleID) }
        UserDefaults.standard.set(ids.sorted(), forKey: Key.leftAlone)
    }
}
