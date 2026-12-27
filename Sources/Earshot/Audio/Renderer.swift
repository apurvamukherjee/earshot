import CoreAudio
import EarshotCore
import os

/// Turns one app's tapped sound into what the speakers get. `render` runs on Core Audio's real-time thread:
/// it never allocates, and never waits for a lock.
final class Renderer: @unchecked Sendable {
    private let shared: OSAllocatedUnfairLock<Mix>
    private let sound = OSAllocatedUnfairLock(initialState: false)
    /// Touched only by the audio thread.
    private var target: Mix
    private var spatializer: Spatializer
    private var heard = false
    private var work: UnsafeMutableBufferPointer<Float>

    private static let largestBuffer = 8192

    init(sampleRate: Double, mix: Mix) {
        shared = OSAllocatedUnfairLock(initialState: mix)
        target = mix
        spatializer = Spatializer(sampleRate: sampleRate, startingAt: mix)
        work = .allocate(capacity: Self.largestBuffer * 2)
        work.initialize(repeating: 0)
    }

    deinit { work.deallocate() }

    func move(to mix: Mix) { shared.withLock { $0 = mix } }

    /// Whether the app has made any sound at all since this started. Without the System Audio Recording
    /// permission macOS hands over pure silence, so one non-zero sample proves the permission is there.
    var hasHeardSound: Bool { sound.withLock { $0 } }

    func render(_ input: UnsafePointer<AudioBufferList>, to output: UnsafeMutablePointer<AudioBufferList>) {
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        for buffer in outputs { buffer.mData.map { _ = memset($0, 0, Int(buffer.mDataByteSize)) } }
        // The tap's stream follows any the output device brings along.
        guard let tapped = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)).last,
              let source = tapped.mData?.assumingMemoryBound(to: Float.self), tapped.mNumberChannels > 0,
              let base = work.baseAddress else { return }
        let channels = Int(tapped.mNumberChannels)
        let frames = min(Int(tapped.mDataByteSize) / MemoryLayout<Float>.size / channels, Self.largestBuffer)
        let second = channels > 1 ? 1 : 0
        for frame in 0 ..< frames {
            let left = source[frame * channels], right = source[frame * channels + second]
            if !heard, left != 0 || right != 0 { heard = sound.withLockIfAvailable { $0 = true; return true } ?? false }
            base[frame * 2] = left
            base[frame * 2 + 1] = right
        }
        // A missed lock only means the window's newest place is heard one buffer later.
        target = shared.withLockIfAvailable { $0 } ?? target
        spatializer.process(left: base, right: base + 1, stride: 2, frames: frames, towards: target)
        write(frames, from: base, to: outputs)
    }

    /// Interleaved or one buffer per channel, the first two channels are left and right. A mono device gets both.
    private func write(_ frames: Int, from base: UnsafeMutablePointer<Float>, to outputs: UnsafeMutableAudioBufferListPointer) {
        let total = outputs.reduce(0) { $0 + Int($1.mNumberChannels) }
        var channel = 0
        for buffer in outputs {
            let channels = Int(buffer.mNumberChannels)
            defer { channel += channels }
            guard channels > 0, let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let room = min(frames, Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / channels)
            for offset in 0 ..< channels where channel + offset < 2 {
                for frame in 0 ..< room {
                    data[frame * channels + offset] = total == 1
                        ? (base[frame * 2] + base[frame * 2 + 1]) / 2
                        : base[frame * 2 + channel + offset]
                }
            }
        }
    }
}
