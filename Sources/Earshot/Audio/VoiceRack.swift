import CoreAudio
import EarshotCore
import Foundation

/// Starts and stops voices on its own queue. Core Audio can take a good part of a second to open a tap, and has been
/// reported to hang while another app holds one; neither may freeze the menu.
final class VoiceRack: @unchecked Sendable {
    struct Wanted: Equatable {
        var objects: Set<AudioObjectID>
        var replaces: Bool
        var mix: Mix
    }

    struct Result: Sendable {
        var voices: [pid_t: Voice] = [:]
        var failed: Set<pid_t> = []
    }

    private let queue = DispatchQueue(label: "com.apurvamukherjee.earshot.voices", qos: .userInitiated)
    /// Touched only on `queue`.
    private var voices: [pid_t: Voice] = [:]

    /// Makes the running voices match `wanted`, keeping the ones that already do.
    /// `fresh` rebuilds all of them, for when the speakers themselves changed.
    func apply(_ wanted: [pid_t: Wanted], fresh: Bool) async -> Result {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                for (pid, voice) in voices {
                    if !fresh, let want = wanted[pid], voice.objects == want.objects, voice.replaces == want.replaces { continue }
                    // Before its successor starts, or the app would be heard twice.
                    voice.stop()
                    voices[pid] = nil
                }
                var result = Result()
                let outputUID = HAL.defaultOutputUID()
                for (pid, want) in wanted where voices[pid] == nil {
                    guard let outputUID else {
                        result.failed.insert(pid)
                        continue
                    }
                    do {
                        voices[pid] = try Voice(objects: want.objects, outputUID: outputUID, replaces: want.replaces, mix: want.mix)
                    } catch {
                        Log.audio.error("no voice for \(pid): \(String(describing: error), privacy: .public)")
                        result.failed.insert(pid)
                    }
                }
                result.voices = voices
                continuation.resume(returning: result)
            }
        }
    }
}
