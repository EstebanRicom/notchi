import Foundation
import Observation

/// Where someone dragged a sprite on the island, and the one they are holding right now.
///
/// A dropped sprite keeps its new spot like its look (see `SessionLookKey`): under the conversation's
/// session id and, when it has one, its name. The spot is saved as shares of the grass, sideways and in
/// depth, so it lands in the same part of the island in the notch and in the floating window at any size.
/// Spots nobody has moved for 60 days are dropped the next time the store loads.
@MainActor
@Observable
final class SpriteSpotStore {
    /// Replaced only by the recorded demo (`IslandDemo`), so it never writes to this Mac's settings.
    static var shared = SpriteSpotStore()
    static let defaultsKey = "spriteSpots"
    static let retention: TimeInterval = 60 * 24 * 60 * 60

    // The isolated-deinit back-deploy shim aborts on macOS 15; this deinit only releases stored properties.
    nonisolated deinit {}

    /// A dropped spot: `x` from the grass's left end (0) to its right end (1), `depth` from the front
    /// edge (0) to as far back as sprites stand (1).
    nonisolated struct Spot: Codable, Equatable {
        var x: CGFloat
        var depth: CGFloat
        var droppedAt: Date
    }

    /// The sprite being held: its session and where its feet are, as an offset from the middle of the
    /// island's bottom edge like `SpritePlace.home`.
    struct Hold: Equatable {
        let sessionId: String
        var feet: CGPoint
        /// When it was picked up, which is when it starts to struggle.
        let since: Date
    }

    private(set) var held: Hold?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    private var spots: [String: Spot]

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        let stored = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode([String: Spot].self, from: $0) } ?? [:]
        let cutoff = now().addingTimeInterval(-Self.retention)
        spots = stored.filter { $0.value.droppedAt >= cutoff }
        if spots.count != stored.count {
            save()
        }
    }

    /// Where the session was last dropped: by its conversation, else by its name.
    func spot(for session: SessionData) -> Spot? {
        SessionLookKey.picks(for: session).lazy.compactMap { self.spots[$0] }.first
    }

    func hold(_ session: SessionData, feet: CGPoint) {
        let since = held?.sessionId == session.id ? held?.since : nil
        held = Hold(sessionId: session.id, feet: feet, since: since ?? now())
    }

    /// Lets go of the held sprite and saves where its feet are, kept on the grass.
    func drop(_ session: SessionData, feet: CGPoint, on grass: GrassSpriteStroll.Area) {
        held = nil
        let spot = Spot(
            x: Self.share(of: feet.x, from: grass.x.lowerBound, to: grass.x.upperBound),
            depth: Self.share(of: feet.y, from: grass.y.upperBound, to: grass.y.lowerBound),
            droppedAt: now()
        )
        for key in SessionLookKey.picks(for: session) {
            spots[key] = spot
        }
        save()
    }

    /// Lets go without moving the sprite, like when the drag is cancelled.
    func release() {
        held = nil
    }

    /// The point on `grass` a saved spot stands for.
    static func feet(for spot: Spot, on grass: GrassSpriteStroll.Area) -> CGPoint {
        CGPoint(
            x: grass.x.lowerBound + spot.x * (grass.x.upperBound - grass.x.lowerBound),
            y: grass.y.upperBound - spot.depth * (grass.y.upperBound - grass.y.lowerBound)
        )
    }

    private static func share(of value: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
        guard end != start else { return 0 }
        return min(1, max(0, (value - start) / (end - start)))
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(spots), forKey: Self.defaultsKey)
    }
}
