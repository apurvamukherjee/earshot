import Foundation

/// Moves one app's stereo sound. Runs on the audio thread: no allocation, no locks, no Objective-C.
public struct Spatializer: Sendable {
    /// Time to cover about two thirds of the way to a new place. Long enough that a dragged window
    /// never clicks, short enough that the sound keeps up with it.
    private static let glideSeconds = 0.06
    /// Where the muffling starts and ends: open air, and through a wall.
    private static let openCutoff = 18000.0
    private static let wallCutoff = 650.0

    private let glide: Float
    private let sampleRate: Double
    private var now: Mix
    private var lowLeft: (Float, Float) = (0, 0)
    private var lowRight: (Float, Float) = (0, 0)

    /// Starts silent in `mix`'s place, so a sound that is taken over fades in where it belongs.
    public init(sampleRate: Double, startingAt mix: Mix) {
        self.sampleRate = sampleRate
        glide = Float(1 - exp(-1 / (Self.glideSeconds * sampleRate)))
        now = mix
        now.level = 0
    }

    /// Changes `frames` samples in place. `stride` is the distance between two samples of one channel.
    public mutating func process(
        left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, stride: Int, frames: Int, towards target: Mix
    ) {
        // One cutoff per buffer: a buffer is about 10 ms, too short to hear the steps.
        let end = now.muffle + (target.muffle - now.muffle) * (1 - pow(1 - glide, Float(frames)))
        let cutoff = Self.openCutoff * pow(Self.wallCutoff / Self.openCutoff, Double(end))
        let low = Float(1 - exp(-2 * .pi * min(cutoff, sampleRate * 0.45) / sampleRate))

        for frame in 0 ..< frames {
            now.left += (target.left - now.left) * glide
            now.right += (target.right - now.right) * glide
            now.fold += (target.fold - now.fold) * glide
            now.muffle += (target.muffle - now.muffle) * glide
            now.level += (target.level - now.level) * glide

            let index = frame * stride
            let inLeft = left[index], inRight = right[index]
            let middle = (inLeft + inRight) / 2
            let dryLeft = (inLeft + (middle - inLeft) * now.fold) * now.left
            let dryRight = (inRight + (middle - inRight) * now.fold) * now.right

            lowLeft.0 += (dryLeft - lowLeft.0) * low
            lowLeft.1 += (lowLeft.0 - lowLeft.1) * low
            lowRight.0 += (dryRight - lowRight.0) * low
            lowRight.1 += (lowRight.0 - lowRight.1) * low

            // In front nothing passes the filter, so an uncovered window sounds exactly as it was made.
            let wet = min(1, now.muffle * 4)
            left[index] = (dryLeft + (lowLeft.1 - dryLeft) * wet) * now.level
            right[index] = (dryRight + (lowRight.1 - dryRight) * wet) * now.level
        }
    }
}
