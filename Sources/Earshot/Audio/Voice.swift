import CoreAudio
import EarshotCore
import Foundation

/// One app's sound, taken from the app and played again from where its window is.
///
/// A process tap reads the app; a private aggregate device joins that tap to the speakers, so reading and playing
/// share one clock. The app is only silent while its tap is being read: if Earshot quits or crashes,
/// the app is heard again at once.
final class Voice: @unchecked Sendable {
    let objects: Set<AudioObjectID>
    /// Whether the app itself is silenced and Earshot's copy heard. Otherwise this only listens.
    let replaces: Bool
    let renderer: Renderer

    private var tap = AudioObjectID(0)
    private var device = AudioObjectID(0)
    private var procedure: AudioDeviceIOProcID?

    init(objects: Set<AudioObjectID>, outputUID: String, replaces: Bool, mix: Mix) throws {
        self.objects = objects
        self.replaces = replaces

        let description = CATapDescription(stereoMixdownOfProcesses: Array(objects))
        description.name = "Earshot"
        description.isPrivate = true
        description.muteBehavior = replaces ? .mutedWhenTapped : .unmuted
        var tap = AudioObjectID(0)
        try AudioError.check(AudioHardwareCreateProcessTap(description, &tap), "creating the tap")

        guard let format = HAL.value(kAudioTapPropertyFormat, of: tap, default: AudioStreamBasicDescription()),
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32, format.mSampleRate > 0 else {
            AudioHardwareDestroyProcessTap(tap)
            throw AudioError(step: "reading the tap's format", status: kAudioDeviceUnsupportedFormatError)
        }
        renderer = Renderer(sampleRate: format.mSampleRate, mix: replaces ? mix : .silent)
        self.tap = tap

        do {
            try play(tapUID: description.uuid.uuidString, outputUID: outputUID)
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    private func play(tapUID: String, outputUID: String) throws {
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Earshot",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            // Zero input channels: opening a headset's microphone would drop Bluetooth to call quality.
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID, kAudioSubDeviceInputChannelsKey: 0]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: tapUID, kAudioSubTapDriftCompensationKey: true]],
        ]
        try AudioError.check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device), "creating the device")
        // No queue: the block runs directly on the real-time thread.
        try AudioError.check(AudioDeviceCreateIOProcIDWithBlock(&procedure, device, nil) { [renderer] _, input, _, output, _ in
            renderer.render(input, to: output)
        }, "adding the audio callback")
        try AudioError.check(AudioDeviceStart(device, procedure), "starting the device")
    }

    /// Gives the app its own sound back. Safe to call twice.
    func stop() {
        if device != 0 {
            if let procedure {
                AudioDeviceStop(device, procedure)
                AudioDeviceDestroyIOProcID(device, procedure)
            }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap) }
        procedure = nil
        device = 0
        tap = 0
    }
}
