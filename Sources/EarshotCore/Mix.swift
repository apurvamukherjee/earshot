import Foundation

/// How strongly a placement is heard. Both run from 0 (no change) to 1 (all of it).
public struct Strength: Equatable, Sendable {
    public var width: Double
    public var room: Double

    public init(width: Double, room: Double) {
        self.width = width
        self.room = room
    }
}

/// The targets the audio thread glides towards for one app.
public struct Mix: Equatable, Sendable {
    /// Gain of each ear. Never above 1, so a moved sound can't clip.
    var left: Float = 1
    var right: Float = 1
    /// How far the two channels fold together, so nothing recorded on the far side is lost at an edge.
    var fold: Float = 0
    /// How muffled, 0...1.
    var muffle: Float = 0
    var level: Float = 1

    /// At full depth a sound drops by this much.
    private static let roomDecibels = -14.0

    public static let untouched = Mix()
    /// Every gain at zero. Used while checking that an app can be heard at all.
    public static let silent: Mix = {
        var mix = Mix()
        mix.level = 0
        return mix
    }()

    private init() {}

    public init(_ placement: Placement, strength: Strength) {
        let pan = placement.pan * strength.width
        let depth = placement.depth * strength.room
        left = Float(pan > 0 ? cos(pan * .pi / 2) : 1)
        right = Float(pan < 0 ? cos(pan * .pi / 2) : 1)
        fold = Float(abs(pan))
        muffle = Float(depth)
        level = Float(pow(10, Self.roomDecibels * depth / 20))
    }
}
