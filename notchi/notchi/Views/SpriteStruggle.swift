import Foundation

/// How a held sprite fights to get down, by how long it has been held.
///
/// It doesn't sway evenly: it thrashes in bursts of quick, uneven jerks from side to side, throwing its
/// body over and stretching down as if to slip free, then hangs for a moment, swinging out and settling
/// like a pendulum, before it tries again. It starts with a burst the moment it's picked up. Each sprite
/// thrashes its own way, drawn from its session's id, and the same on every frame.
struct SpriteStruggle: Equatable {
    /// Turned about the top of its head, where it is held.
    var degrees: Double = 0
    var xOffset: CGFloat = 0
    /// Downwards, as it pulls away.
    var yOffset: CGFloat = 0
    /// How much taller than its size it is drawn, from the top: stretched as it pulls, a little while it hangs.
    var stretch: CGFloat = 1

    static let still = SpriteStruggle()

    static let burstLengths: ClosedRange<Double> = 0.5...1.0
    static let restLengths: ClosedRange<Double> = 0.35...0.8
    static let jerkLengths: ClosedRange<Double> = 0.07...0.11
    /// The share of a jerk spent moving; it holds the rest, so each one lands like a tug.
    static let snapShare = 0.55
    static let jerkAngles: ClosedRange<Double> = 10...24
    static let jerkThrows: ClosedRange<CGFloat> = 1...3
    static let jerkTugs: ClosedRange<CGFloat> = 0...2
    static let jerkStretches: ClosedRange<CGFloat> = 1...1.07
    /// How stretched it hangs while it rests.
    static let hangingStretch: CGFloat = 1.03
    /// How fast its swing dies down after a burst, and how fast it swings.
    static let settleRate = 6.0
    static let swingFrequency = 1.8

    private struct Burst {
        let length: Double
        let rest: Double
        let jerk: Double
        let firstSign: Double
    }

    /// - Parameter elapsed: how long it has been held.
    static func at(_ elapsed: TimeInterval, seed: String) -> SpriteStruggle {
        guard elapsed >= 0 else { return still }
        var start = 0.0
        for index in 0..<100_000 {
            let burst = burst(index, seed: seed)
            let local = elapsed - start
            if local < burst.length {
                return thrashing(local, in: burst, index: index, seed: seed)
            }
            if local < burst.length + burst.rest {
                let last = jerk(Int((burst.length / burst.jerk).rounded(.up)) - 1, of: burst, index: index, seed: seed)
                return hanging(local - burst.length, after: last)
            }
            start += burst.length + burst.rest
        }
        return still
    }

    private static func thrashing(_ local: TimeInterval, in burst: Burst, index: Int, seed: String) -> SpriteStruggle {
        let number = Int(local / burst.jerk)
        let from = number == 0
            ? (index == 0 ? still : SpriteStruggle(stretch: hangingStretch))
            : jerk(number - 1, of: burst, index: index, seed: seed)
        let to = jerk(number, of: burst, index: index, seed: seed)
        let progress = min(1, (local - Double(number) * burst.jerk) / (burst.jerk * snapShare))
        let eased = 1 - pow(1 - progress, 3)
        func blend(_ a: Double, _ b: Double) -> Double { a + (b - a) * eased }
        return SpriteStruggle(
            degrees: blend(from.degrees, to.degrees),
            xOffset: CGFloat(blend(Double(from.xOffset), Double(to.xOffset))),
            yOffset: CGFloat(blend(Double(from.yOffset), Double(to.yOffset))),
            stretch: CGFloat(blend(Double(from.stretch), Double(to.stretch)))
        )
    }

    private static func hanging(_ since: TimeInterval, after last: SpriteStruggle) -> SpriteStruggle {
        let decay = exp(-since * settleRate)
        let swing = cos(since * 2 * .pi * swingFrequency)
        return SpriteStruggle(
            degrees: last.degrees * decay * swing,
            xOffset: last.xOffset * CGFloat(decay * swing),
            yOffset: last.yOffset * CGFloat(decay),
            stretch: hangingStretch + (last.stretch - hangingStretch) * CGFloat(decay)
        )
    }

    private static func burst(_ index: Int, seed: String) -> Burst {
        var random = StableRandom(key: "\(seed)|struggle|\(index)")
        return Burst(
            length: pick(burstLengths, &random),
            rest: pick(restLengths, &random),
            jerk: pick(jerkLengths, &random),
            firstSign: random.next() % 2 == 0 ? 1 : -1
        )
    }

    /// Where jerk `number` of a burst throws the sprite: each one to the other side from the last.
    private static func jerk(_ number: Int, of burst: Burst, index: Int, seed: String) -> SpriteStruggle {
        var random = StableRandom(key: "\(seed)|struggle|\(index)|\(number)")
        let side = number % 2 == 0 ? burst.firstSign : -burst.firstSign
        return SpriteStruggle(
            degrees: side * pick(jerkAngles, &random),
            xOffset: CGFloat(side) * CGFloat(pick(jerkThrows.doubles, &random)),
            yOffset: CGFloat(pick(jerkTugs.doubles, &random)),
            stretch: CGFloat(pick(jerkStretches.doubles, &random))
        )
    }

    private static func pick(_ range: ClosedRange<Double>, _ random: inout StableRandom) -> Double {
        let unit = Double(random.next() >> 11) / Double(1 << 53)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}

private extension ClosedRange where Bound == CGFloat {
    var doubles: ClosedRange<Double> { Double(lowerBound)...Double(upperBound) }
}
