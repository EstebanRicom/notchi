import SwiftUI

/// Island sprites grow as their session's context window fills, so the session closest to running out is the
/// biggest one on the grass. Only the size changes; the creature stays the same.
///
/// The growth is one more factor of a sprite's size: `SpritePlace` carries it, stops it at the island's
/// ceiling from where the sprite stands, and is where the tap target, the hover name and the floating
/// window's hover read the grown size from.
enum SpriteGrowth {
    /// How much bigger than its normal size a sprite is drawn once the context window is full.
    static let fullContextGrowth: CGFloat = 0.4
    static let animation = Animation.easeInOut(duration: 0.6)

    static func scale(contextTokens: Int?, contextWindowTokens: Int) -> CGFloat {
        guard let contextTokens else { return 1 }
        let fraction = ContextUsage(usedTokens: contextTokens, windowTokens: contextWindowTokens).fraction
        return 1 + fullContextGrowth * CGFloat(max(0, fraction))
    }

    static func scale(for session: SessionData) -> CGFloat {
        scale(contextTokens: session.contextTokens, contextWindowTokens: session.contextWindowTokens)
    }
}

/// Grows a sprite from its feet, easing to the new size when its session's context changes or the room
/// over its head does.
struct SpriteGrowthEffect: ViewModifier {
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // Scoped to the scale, so the sprite sheet stepping to its next frame underneath never eases along.
        content.animation(reduceMotion ? nil : SpriteGrowth.animation) {
            $0.scaleEffect(scale, anchor: .bottom)
        }
    }
}
