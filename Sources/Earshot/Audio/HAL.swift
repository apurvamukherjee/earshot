import CoreAudio
import Foundation

struct AudioError: Error, CustomStringConvertible {
    let step: String
    let status: OSStatus

    var description: String { "\(step) failed (\(status))" }

    static func check(_ status: OSStatus, _ step: String) throws {
        guard status == noErr else { throw AudioError(step: step, status: status) }
    }
}

/// Reads and watches Core Audio properties.
enum HAL {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
    }

    /// `nil` when the object is gone, which happens whenever an app quits between two reads.
    static func value<Value: BitwiseCopyable>(
        _ selector: AudioObjectPropertySelector, of object: AudioObjectID, default initial: Value
    ) -> Value? {
        var address = address(selector), value = initial, size = UInt32(MemoryLayout<Value>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    static func flag(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> Bool {
        value(selector, of: object, default: UInt32(0)) == 1
    }

    static func objects(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> [AudioObjectID] {
        var address = address(selector), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    static func defaultOutputUID() -> String? {
        guard let device = value(kAudioHardwarePropertyDefaultOutputDevice, of: system, default: AudioObjectID(0)), device != 0 else {
            return nil
        }
        var address = address(kAudioDevicePropertyDeviceUID)
        var uid: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid) == noErr else { return nil }
        return uid?.takeRetainedValue() as String?
    }
}

/// Calls back on the main thread when a property changes, until it is released.
final class PropertyWatch {
    private let object: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let block: AudioObjectPropertyListenerBlock

    init(_ selector: AudioObjectPropertySelector, of object: AudioObjectID, changed: @escaping @MainActor () -> Void) {
        self.object = object
        address = HAL.address(selector)
        block = { _, _ in MainActor.assumeIsolated { changed() } }
        let status = AudioObjectAddPropertyListenerBlock(object, &address, .main, block)
        if status != noErr { Log.audio.error("watching \(selector) on \(object) failed: \(status)") }
    }

    deinit {
        AudioObjectRemovePropertyListenerBlock(object, &address, .main, block)
    }
}
