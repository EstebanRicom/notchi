import AppKit
import SwiftUI
import XCTest
@testable import notchi

@MainActor
final class SpriteGrowthTests: XCTestCase {
    func testSpriteKeepsItsSizeWhileContextIsUnknown() {
        XCTAssertEqual(SpriteGrowth.scale(contextTokens: nil, contextWindowTokens: 200_000), 1)
    }

    func testSpriteKeepsItsSizeWithAnEmptyContext() {
        XCTAssertEqual(SpriteGrowth.scale(contextTokens: 0, contextWindowTokens: 200_000), 1)
    }

    func testSpriteGrowsWithTheContext() {
        XCTAssertEqual(SpriteGrowth.scale(contextTokens: 100_000, contextWindowTokens: 200_000), 1.2, accuracy: 0.0001)
    }

    func testFullContextIsTheBiggestSprite() {
        XCTAssertEqual(SpriteGrowth.scale(contextTokens: 200_000, contextWindowTokens: 200_000), 1.4, accuracy: 0.0001)
    }

    func testContextPastTheWindowDoesNotGrowFurther() {
        XCTAssertEqual(SpriteGrowth.scale(contextTokens: 900_000, contextWindowTokens: 200_000), 1.4, accuracy: 0.0001)
    }

    func testBrokenCountsNeverShrinkTheSprite() {
        XCTAssertEqual(SpriteGrowth.scale(contextTokens: -5_000, contextWindowTokens: 200_000), 1)
        XCTAssertEqual(SpriteGrowth.scale(contextTokens: 0, contextWindowTokens: 0), 1)
    }

    // Rendered for real: a sprite has to grow up and out from its feet, not from its middle.
    func testGrownSpriteKeepsItsFeetWhereTheyWere() throws {
        let canvas = 60
        let view = ZStack(alignment: .bottom) {
            Color.clear
            Color.red
                .frame(width: 20, height: 20)
                .modifier(SpriteGrowthEffect(scale: 1.4))
        }
        .frame(width: CGFloat(canvas), height: CGFloat(canvas))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))

        func isPainted(x: Int, fromBottom: Int) -> Bool {
            (bitmap.colorAt(x: x, y: canvas - 1 - fromBottom)?.alphaComponent ?? 0) > 0.5
        }

        // 20pt grown 1.4x is 28pt: still on the bottom edge, 8pt taller and 4pt wider on each side.
        XCTAssertTrue(isPainted(x: 30, fromBottom: 0))
        XCTAssertTrue(isPainted(x: 30, fromBottom: 26))
        XCTAssertFalse(isPainted(x: 30, fromBottom: 29))
        XCTAssertTrue(isPainted(x: 17, fromBottom: 10))
        XCTAssertFalse(isPainted(x: 14, fromBottom: 10))
    }

    // MARK: - Under the notch

    private static let clockStart = Date(timeIntervalSinceReferenceDate: 1_000)
    private let notchHeights: [CGFloat] = [24, 32, 38]
    private let panelScales: [CGFloat] = [1, 1.25]
    private let sessionCounts = [1, 3, 7, 9]

    /// The island as the notch panel lays it out. The standard panel on a 32pt notch has a 150.2pt island
    /// whose top 40pt lie behind the notch and the header buttons.
    private func notchIsland(notchHeight: CGFloat = 32, panelScale: CGFloat = 1) -> (size: CGSize, ceiling: CGFloat) {
        let contentHeight = NotchConstants.expandedContentHeight(notchHeight: notchHeight)
        return (
            CGSize(
                width: NotchConstants.expandedPanelContentWidth * panelScale,
                height: (contentHeight * 0.3 + notchHeight) * panelScale
            ),
            NotchContentView.islandCeiling(notchHeight: notchHeight, panelScale: panelScale)
        )
    }

    /// A sprite standing still with its feet `yOffset` from the bottom edge of the standard notch island.
    private func standingPlace(
        yOffset: CGFloat,
        growth: CGFloat = 1.4,
        size: CGFloat = 64,
        islandHeight: CGFloat = 150.2,
        ceiling: CGFloat? = 40
    ) -> SpritePlace {
        SpritePlace(
            home: CGPoint(x: 0, y: yOffset),
            size: size,
            growth: growth,
            headroom: ceiling.map { islandHeight - $0 },
            stroll: GrassSpriteStroll(
                seed: "standing",
                clock: StrollClock(),
                room: GrassSpriteStroll.Area(x: 0...0, y: 0...0),
                reduceMotion: true
            )
        )
    }

    /// Sessions placed one after another, as the store places them, each with its context window full.
    private func fullSessions(_ count: Int) -> [SessionData] {
        var sessions: [SessionData] = []
        for index in 0..<count {
            let session = SessionData(
                sessionId: "grown-\(index)-\(UUID().uuidString)",
                cwd: "/tmp",
                existingXPositions: sessions.map(\.spriteXPosition),
                sessionStartTime: Self.clockStart
            )
            session.updateContextTokens(SessionData.standardContextWindow)
            sessions.append(session)
        }
        return sessions
    }

    /// Two hours of a stroll, four times a second.
    private func sampleDates() -> [Date] {
        stride(from: 0, through: 2 * 3600, by: 0.25).map(Self.clockStart.addingTimeInterval)
    }

    /// An hour of a stroll, once a second: enough to catch every spot a sprite rests on, for the tests
    /// that look at many islands.
    private func restingDates() -> [Date] {
        stride(from: 0, through: 3600, by: 1).map(Self.clockStart.addingTimeInterval)
    }

    // Feet 5pt up leave 150.2 - 5 - 40 = 105.2pt under the ceiling, and a full sprite is 89.6pt tall.
    func testSpriteAtTheFrontGrowsAllTheWayUnderTheCeiling() {
        XCTAssertEqual(standingPlace(yOffset: -5).size(at: Self.clockStart), 89.6, accuracy: 0.0001)
    }

    // Feet 40pt up leave 150.2 - 40 - 40 = 70.2pt for the 64pt sprite.
    func testSpriteFurtherBackStopsGrowingAtTheCeiling() {
        XCTAssertEqual(standingPlace(yOffset: -40).growth(atDepth: -40), 70.2 / 64, accuracy: 0.0001)
        XCTAssertEqual(standingPlace(yOffset: -40).size(at: Self.clockStart), 70.2, accuracy: 0.0001)
    }

    // 150.2 - 40 leaves 110.2pt under the ceiling, so a 64pt sprite's feet go no higher than 46.2pt,
    // and standing there it has no room left to grow into.
    func testSpriteAtTheBackKeepsItsOwnSize() {
        XCTAssertEqual(standingPlace(yOffset: -46.2).size(at: Self.clockStart), 64, accuracy: 0.0001)
        XCTAssertEqual(standingPlace(yOffset: -46.2, growth: 1).size(at: Self.clockStart), 64)
    }

    func testRoomUnderTheCeilingNeverGrowsASpritePastItsContext() {
        XCTAssertEqual(standingPlace(yOffset: -5, growth: 1.1).size(at: Self.clockStart), 70.4, accuracy: 0.0001)
    }

    func testLowerCeilingLeavesLessRoomToGrow() {
        let lower = standingPlace(yOffset: -30, ceiling: 50)

        XCTAssertEqual(lower.size(at: Self.clockStart), 70.2, accuracy: 0.0001)
        XCTAssertLessThan(lower.size(at: Self.clockStart), standingPlace(yOffset: -30).size(at: Self.clockStart))
    }

    // The crowd's smaller sprites have more room over their heads, so they show more of their growth.
    func testSmallerSpriteOfACrowdedIslandGrowsFurtherFromTheSameSpot() {
        let full = standingPlace(yOffset: -40)
        let crowded = standingPlace(yOffset: -40, size: 48)

        XCTAssertEqual(full.size(at: Self.clockStart) / full.size, 70.2 / 64, accuracy: 0.0001)
        XCTAssertEqual(crowded.size(at: Self.clockStart) / crowded.size, 1.4, accuracy: 0.0001)
    }

    // An island with less than a sprite's height under its ceiling: the sprite keeps to the bottom edge
    // and to its own size.
    func testSpriteNeverShrinksOnAnIslandTooLowForIt() throws {
        let session = try XCTUnwrap(fullSessions(1).first)
        let place = try XCTUnwrap(SpriteLayout.places(
            for: [session],
            islandSize: CGSize(width: 402, height: 90),
            ceiling: 40,
            panelScale: 1,
            reduceMotion: false
        )[session.id])

        XCTAssertEqual(place.home.y, -5)
        XCTAssertEqual(place.growth, 1.4, accuracy: 0.0001)
        XCTAssertTrue(sampleDates().allSatisfy { place.size(at: $0) == 64 })
    }

    // The depths sprites stand at are measured with their size before growth, so a full context moves nobody.
    func testGrowingMovesNoSpriteAndKeepsTheRoomBetweenThem() {
        let island = notchIsland()
        let sessions = fullSessions(7)
        let grown = SpriteLayout.places(for: sessions, islandSize: island.size, ceiling: island.ceiling, panelScale: 1, reduceMotion: false)
        sessions.forEach { $0.updateContextTokens(0) }
        let plain = SpriteLayout.places(for: sessions, islandSize: island.size, ceiling: island.ceiling, panelScale: 1, reduceMotion: false)

        for session in sessions {
            XCTAssertEqual(grown[session.id]?.home, plain[session.id]?.home)
            XCTAssertEqual(grown[session.id]?.size, plain[session.id]?.size)
            XCTAssertEqual(grown[session.id]?.stroll, plain[session.id]?.stroll)
            XCTAssertEqual(grown[session.id]?.growth ?? 0, 1.4, accuracy: 0.0001)
            XCTAssertEqual(plain[session.id]?.growth, 1)
        }
    }

    func testEverySpriteStandsBetweenTheCeilingAndTheBottomEdgeBeforeItGrows() {
        let dates = restingDates()
        for notchHeight in notchHeights {
            for panelScale in panelScales {
                let island = notchIsland(notchHeight: notchHeight, panelScale: panelScale)
                for count in sessionCounts {
                    let places = SpriteLayout.places(
                        for: fullSessions(count),
                        islandSize: island.size,
                        ceiling: island.ceiling,
                        panelScale: panelScale,
                        reduceMotion: false
                    )
                    let description = "notch \(notchHeight), panel \(panelScale), \(count) sprites"

                    XCTAssertEqual(places.count, count, description)
                    for place in places.values {
                        let depths = dates.map { place.position(at: $0).y } + [place.home.y]
                        // The whole frame counts: a speech bubble is drawn up to its first row.
                        let highestFrameTop = -(depths.min() ?? 0) + place.size

                        XCTAssertLessThanOrEqual(highestFrameTop, island.size.height - island.ceiling + 0.001, description)
                        XCTAssertLessThanOrEqual(depths.max() ?? 0, -5 + 0.001, description)
                    }
                }
            }
        }
    }

    func testNoGrownSpriteCrossesTheCeilingWhereverItStrolls() {
        let dates = restingDates()
        for notchHeight in notchHeights {
            for panelScale in panelScales {
                let island = notchIsland(notchHeight: notchHeight, panelScale: panelScale)
                for count in sessionCounts {
                    let places = SpriteLayout.places(
                        for: fullSessions(count),
                        islandSize: island.size,
                        ceiling: island.ceiling,
                        panelScale: panelScale,
                        reduceMotion: false
                    )
                    let description = "notch \(notchHeight), panel \(panelScale), \(count) sprites"

                    for place in places.values {
                        for date in dates {
                            let size = place.size(at: date)
                            let frameTop = -place.position(at: date).y + size

                            XCTAssertGreaterThanOrEqual(size, place.size, description)
                            XCTAssertLessThanOrEqual(size, place.size * 1.4 + 0.0001, description)
                            XCTAssertLessThanOrEqual(frameTop, island.size.height - island.ceiling + 0.001, description)
                        }
                    }
                }
            }
        }
    }

    // The cap is measured from where the sprite stands now: walking up the grass it shrinks back towards
    // its own size, and walking down it grows again.
    func testGrowthFollowsASpriteStrollingUpAndDownTheGrass() {
        // Feet 30pt up leave 80.2pt under the ceiling, and the stroll takes them 8pt either way.
        let place = SpritePlace(
            home: CGPoint(x: 0, y: -30),
            size: 64,
            growth: 1.4,
            headroom: 150.2 - 40,
            stroll: GrassSpriteStroll(
                seed: "up-and-down",
                clock: StrollClock(runningSince: Self.clockStart),
                room: GrassSpriteStroll.Area(x: -20...20, y: -8...8),
                reduceMotion: false
            )
        )
        var sizeAtDepth: [CGFloat: CGFloat] = [:]

        for date in sampleDates() {
            let depth = place.position(at: date).y
            let size = place.size(at: date)

            XCTAssertEqual(size, 110.2 + depth, accuracy: 0.0001)
            sizeAtDepth[depth] = size
        }
        let highest = sizeAtDepth.keys.min() ?? 0
        let lowest = sizeAtDepth.keys.max() ?? 0

        XCTAssertLessThan(highest, -33)
        XCTAssertGreaterThan(lowest, -27)
        XCTAssertLessThan(sizeAtDepth[highest] ?? 0, sizeAtDepth[lowest] ?? 0)
    }

    // MARK: - In the floating window

    // Its island is 240.2pt tall under the same 40pt of header buttons, which leaves a sprite far more room
    // over its head than the notch does: 100pt up it still grows all the way, and only right at the back,
    // 136.2pt up, has it none left.
    func testFloatingWindowsIslandLeavesMostSpritesRoomToGrowAllTheWay() {
        let height = FloatingPanelContentView.islandHeight(headerHeight: 32, panelScale: 1)
        let ceiling = FloatingPanelContentView.islandCeiling(panelScale: 1)
        func size(yOffset: CGFloat) -> CGFloat {
            standingPlace(yOffset: yOffset, islandHeight: height, ceiling: ceiling).size(at: Self.clockStart)
        }

        XCTAssertEqual(size(yOffset: -5), 89.6, accuracy: 0.0001)
        XCTAssertEqual(size(yOffset: -100), 89.6, accuracy: 0.0001)
        XCTAssertEqual(size(yOffset: -120), 80.2, accuracy: 0.0001)
        XCTAssertEqual(size(yOffset: -136.2), 64, accuracy: 0.0001)
    }

    func testNoGrownSpriteCrossesTheFloatingWindowsCeilingEither() {
        let dates = restingDates()
        for panelScale in panelScales {
            let island = CGSize(
                width: NotchConstants.expandedPanelContentWidth * panelScale + 2 * FloatingPanelContentView.horizontalInset,
                height: FloatingPanelContentView.islandHeight(headerHeight: 32, panelScale: panelScale)
            )
            let ceiling = FloatingPanelContentView.islandCeiling(panelScale: panelScale)

            for count in sessionCounts {
                let places = SpriteLayout.places(
                    for: fullSessions(count),
                    islandSize: island,
                    ceiling: ceiling,
                    panelScale: panelScale,
                    reduceMotion: false
                )
                let description = "panel \(panelScale), \(count) sprites"

                XCTAssertEqual(places.count, count, description)
                for place in places.values {
                    for date in dates {
                        let room = island.height - ceiling + place.position(at: date).y
                        let size = place.size(at: date)

                        // All the way wherever that fits, and as far as fits where it doesn't.
                        XCTAssertEqual(size, min(place.size * 1.4, max(place.size, room)), accuracy: 0.0001, description)
                        XCTAssertLessThanOrEqual(size, room + 0.001, description)
                    }
                }
            }
        }
    }

    // An island that passes no ceiling still ends at its top edge, where a taller sprite would be cut off.
    func testIslandWithoutACeilingStopsASpriteAtItsTopEdge() {
        XCTAssertEqual(standingPlace(yOffset: -100, islandHeight: 180, ceiling: 0).size(at: Self.clockStart), 80, accuracy: 0.0001)
    }

    func testPlaceMadeWithoutHeadroomGrowsFreely() {
        let place = standingPlace(yOffset: -100, islandHeight: 180, ceiling: nil)

        XCTAssertNil(place.headroom)
        XCTAssertEqual(place.size(at: Self.clockStart), 89.6, accuracy: 0.0001)
    }

    func testPlaceTakesItsGrowthFromItsSessionsContext() throws {
        let island = notchIsland()
        let session = SessionData(sessionId: "half-full", provider: .claude, cwd: "/tmp/project")
        session.updateContextTokens(100_000)

        let place = try XCTUnwrap(SpriteLayout.places(
            for: [session],
            islandSize: island.size,
            ceiling: island.ceiling,
            panelScale: 1,
            reduceMotion: true
        )[session.id])

        XCTAssertEqual(place.growth, 1.2, accuracy: 0.0001)
        XCTAssertEqual(place.headroom ?? 0, 110.2, accuracy: 0.0001)
        XCTAssertEqual(
            place.size(at: Self.clockStart),
            64 * min(1.2, max(1, (110.2 + place.home.y) / 64)),
            accuracy: 0.0001
        )
    }

    func testSessionGrowsAgainstItsOwnWindow() {
        let session = SessionData(sessionId: "growing", provider: .claude, cwd: "/tmp/project")
        XCTAssertEqual(SpriteGrowth.scale(for: session), 1)

        session.updateContextTokens(100_000)
        XCTAssertEqual(SpriteGrowth.scale(for: session), 1.2, accuracy: 0.0001)

        // Past 200k the session is taken as a 1M window, so the same sprite is a quarter full again.
        session.updateContextTokens(250_000)
        XCTAssertEqual(SpriteGrowth.scale(for: session), 1.1, accuracy: 0.0001)
    }
}
