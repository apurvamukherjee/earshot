@testable import EarshotCore
import Foundation
import Testing

private let rate = 48000.0
private let full = Strength(width: 1, room: 1)

/// Plays a stereo sine through a spatializer and returns each ear's RMS once it has settled.
private func loudness(_ mix: Mix, hertz: Double = 440, left: Float = 0.5, right: Float = 0.5) -> (left: Float, right: Float) {
    var spatializer = Spatializer(sampleRate: rate, startingAt: mix)
    var sum: (Float, Float) = (0, 0)
    let frames = 512, buffers = 200
    for buffer in 0 ..< buffers {
        var samples = (0 ..< frames).flatMap { frame -> [Float] in
            let wave = Float(sin(2 * .pi * hertz * Double(buffer * frames + frame) / rate))
            return [wave * left, wave * right]
        }
        samples.withUnsafeMutableBufferPointer {
            let base = $0.baseAddress!
            spatializer.process(left: base, right: base + 1, stride: 2, frames: frames, towards: mix)
        }
        guard buffer >= buffers / 2 else { continue }
        for frame in 0 ..< frames {
            sum.0 += samples[frame * 2] * samples[frame * 2]
            sum.1 += samples[frame * 2 + 1] * samples[frame * 2 + 1]
        }
    }
    let count = Float(frames * buffers / 2)
    return ((sum.0 / count).squareRoot(), (sum.1 / count).squareRoot())
}

private func near(_ a: Float, _ b: Float, _ tolerance: Float = 0.005) -> Bool { abs(a - b) < tolerance }

@Suite struct SpatializerTests {
    private let plain: Float = 0.5 / Float(2).squareRoot()

    @Test func inFrontAndCentredIsUnchanged() {
        let heard = loudness(Mix(Placement(pan: 0, depth: 0), strength: full))
        #expect(near(heard.left, plain) && near(heard.right, plain))
    }

    @Test func sideDecidesTheEar() {
        let heard = loudness(Mix(Placement(pan: -1, depth: 0), strength: full))
        #expect(near(heard.left, plain))
        #expect(heard.right < 0.001)
    }

    @Test func soundRecordedOnTheFarSideIsStillHeard() {
        let heard = loudness(Mix(Placement(pan: -1, depth: 0), strength: full), left: 0, right: 0.5)
        #expect(near(heard.left, plain / 2))
    }

    @Test func nextRoomLosesTrebleMoreThanBass() {
        let behind = Mix(Placement(pan: 0, depth: 1), strength: full)
        let bass = loudness(behind, hertz: 100).left, treble = loudness(behind, hertz: 6000).left
        #expect(bass > 0.05)
        #expect(bass < plain / 3)
        #expect(treble < bass / 20)
    }

    @Test func zeroStrengthChangesNothing() {
        let mix = Mix(Placement(pan: 1, depth: 1), strength: Strength(width: 0, room: 0))
        #expect(mix == .untouched)
    }

    @Test func loudestSoundNeverClipsAnywhere() {
        for pan in stride(from: -1.0, through: 1, by: 0.25) {
            for depth in [0.0, 0.5, 1] {
                let mix = Mix(Placement(pan: pan, depth: depth), strength: full)
                var spatializer = Spatializer(sampleRate: rate, startingAt: mix)
                var samples = [Float](repeating: 1, count: 9600)
                samples.withUnsafeMutableBufferPointer {
                    spatializer.process(left: $0.baseAddress!, right: $0.baseAddress! + 1, stride: 2, frames: 4800, towards: mix)
                }
                #expect(samples.allSatisfy { abs($0) <= 1.0001 })
            }
        }
    }

    /// A jump from one side to the other must glide: no step between two samples big enough to click.
    @Test func movingNeverClicks() {
        let left = Mix(Placement(pan: -1, depth: 0), strength: full), right = Mix(Placement(pan: 1, depth: 1), strength: full)
        var spatializer = Spatializer(sampleRate: rate, startingAt: left)
        var last: Float = 0, step: Float = 0
        for buffer in 0 ..< 40 {
            var samples = [Float](repeating: 0.5, count: 1024)
            samples.withUnsafeMutableBufferPointer {
                spatializer.process(left: $0.baseAddress!, right: $0.baseAddress! + 1, stride: 2, frames: 512,
                                    towards: buffer < 20 ? left : right)
            }
            for frame in 0 ..< 512 {
                step = max(step, abs(samples[frame * 2] - last))
                last = samples[frame * 2]
            }
        }
        #expect(step < 0.005)
    }

    /// 512 frames are due every 10.7 ms. One app may use a small slice of that, even in a debug build on CI.
    @Test func fitsTheAudioDeadline() {
        let mix = Mix(Placement(pan: 0.5, depth: 0.5), strength: full)
        var spatializer = Spatializer(sampleRate: rate, startingAt: mix)
        var samples = [Float](repeating: 0.1, count: 1024)
        let elapsed = ContinuousClock().measure {
            for _ in 0 ..< 1000 {
                samples.withUnsafeMutableBufferPointer {
                    spatializer.process(left: $0.baseAddress!, right: $0.baseAddress! + 1, stride: 2, frames: 512, towards: mix)
                }
            }
        }
        print("per buffer: \(elapsed / 1000)")
        #expect(elapsed / 1000 < .milliseconds(1))
    }
}
