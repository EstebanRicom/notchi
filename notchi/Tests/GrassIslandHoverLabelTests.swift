import AppKit
import SwiftUI
import XCTest
@testable import notchi

@MainActor
final class GrassIslandHoverLabelTests: XCTestCase {
    func testHoveredSpriteShowsTheClaudeSessionName() {
        let session = SessionData(sessionId: "named", provider: .claude, cwd: "/tmp/project")
        session.updateClaudeSessionName("billing-fix")

        XCTAssertEqual(GrassIslandView.hoverLabel(for: session), "billing-fix")
    }

    func testHoveredSpriteWithoutANameShowsItsFolder() {
        let session = SessionData(sessionId: "unnamed", provider: .claude, cwd: "/tmp/project")

        XCTAssertEqual(GrassIslandView.hoverLabel(for: session), session.projectName)
    }

    // MARK: - Placement

    /// The standard panel on a 32pt notch: a 150pt island whose top 32pt lie behind the notch.
    private let islandHeight: CGFloat = 150
    private let notchHeight: CGFloat = 32
    private let labelHeight = SpriteNameLabelPosition.labelHeight(panelScale: 1)
    /// Every height `SessionData` can give a sprite, from the back of the island to the front.
    private let spriteYOffsets = stride(from: CGFloat(-55), through: -5, by: 1)

    private func position(
        _ placement: IslandPlacement,
        spriteX: CGFloat = 40,
        spriteYOffset: CGFloat,
        spriteSize: CGFloat = 64,
        labelHeight: CGFloat? = nil
    ) -> SpriteNameLabelPosition {
        SpriteNameLabelPosition.resolve(
            placement: placement,
            spriteX: spriteX,
            spriteYOffset: spriteYOffset,
            spriteSize: spriteSize,
            labelHeight: labelHeight ?? self.labelHeight
        )
    }

    func testFloatingIslandKeepsTheNameAboveTheSprite() {
        for spriteYOffset in spriteYOffsets {
            XCTAssertEqual(
                position(.floating, spriteYOffset: spriteYOffset),
                SpriteNameLabelPosition(side: .above, offset: CGSize(width: 40, height: spriteYOffset - 66))
            )
        }
    }

    // The window's island keeps its sprites, grown or not, 40pt under its top edge, which is room for the
    // 17pt name and its gap over any of them, wherever they stroll.
    func testFloatingWindowsIslandHasRoomForTheNameOverEverySprite() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let dates = stride(from: 0, through: 3600, by: 1).map(start.addingTimeInterval)

        for panelScale in [CGFloat(1), 1.25] {
            let island = CGSize(
                width: NotchConstants.expandedPanelContentWidth * panelScale + 2 * FloatingPanelContentView.horizontalInset,
                height: FloatingPanelContentView.islandHeight(headerHeight: 32, panelScale: panelScale)
            )
            let labelHeight = SpriteNameLabelPosition.labelHeight(panelScale: panelScale)
            for count in [1, 3, 7] {
                var sessions: [SessionData] = []
                for index in 0..<count {
                    let session = SessionData(
                        sessionId: "named-\(index)-\(UUID().uuidString)",
                        cwd: "/tmp",
                        existingXPositions: sessions.map(\.spriteXPosition),
                        sessionStartTime: start
                    )
                    session.updateContextTokens(SessionData.standardContextWindow)
                    sessions.append(session)
                }
                let places = SpriteLayout.places(
                    for: sessions,
                    islandSize: island,
                    ceiling: FloatingPanelContentView.islandCeiling(panelScale: panelScale),
                    panelScale: panelScale,
                    reduceMotion: false
                )

                for place in places.values {
                    for date in dates {
                        let spot = place.position(at: date)
                        let label = position(
                            .floating,
                            spriteX: spot.x,
                            spriteYOffset: spot.y,
                            spriteSize: place.size(at: date),
                            labelHeight: labelHeight
                        )

                        XCTAssertEqual(label.side, .above)
                        // Its top edge, up from the island's bottom edge.
                        XCTAssertLessThanOrEqual(-label.offset.height + labelHeight, island.height, "\(count) at \(panelScale)")
                    }
                }
            }
        }
    }

    // MARK: - Around a sprite that has grown

    // A sprite grows up and out from its feet, and the name is placed around the size it is drawn at.
    // 64pt grown 1.4x is 89.6pt: 25.6pt taller, and 12.8pt wider on each side.
    private let grownSize: CGFloat = 89.6

    func testNameAboveAGrownSpriteRisesWithIt() {
        let plain = position(.floating, spriteYOffset: -5)
        let grown = position(.floating, spriteYOffset: -5, spriteSize: grownSize)

        XCTAssertEqual(grown.side, .above)
        XCTAssertEqual(grown.offset.width, plain.offset.width)
        XCTAssertEqual(grown.offset.height - plain.offset.height, -25.6, accuracy: 0.0001)
    }

    // The feet stay where the name hangs from.
    func testNameUnderAGrownSpriteStaysPut() {
        XCTAssertEqual(
            position(.notch, spriteYOffset: -40, spriteSize: grownSize),
            position(.notch, spriteYOffset: -40)
        )
    }

    func testNameBesideAGrownSpriteIsPushedOutward() {
        let right = position(.notch, spriteX: -120, spriteYOffset: -5, spriteSize: grownSize)
        let left = position(.notch, spriteX: 120, spriteYOffset: -5, spriteSize: grownSize)

        XCTAssertEqual(right.side, .right)
        XCTAssertEqual(right.offset.width - position(.notch, spriteX: -120, spriteYOffset: -5).offset.width, 12.8, accuracy: 0.0001)
        XCTAssertEqual(right.offset.height, -5)
        XCTAssertEqual(left.side, .left)
        XCTAssertEqual(left.offset.width - position(.notch, spriteX: 120, spriteYOffset: -5).offset.width, -12.8, accuracy: 0.0001)
        XCTAssertEqual(left.offset.height, -5)
    }

    // The crowd's smaller sprites pull a name beside them in by the same rule.
    func testNameBesideASmallerSpriteOfACrowdStandsCloser() {
        XCTAssertEqual(
            position(.notch, spriteX: -120, spriteYOffset: -5, spriteSize: 48),
            SpriteNameLabelPosition(side: .right, offset: CGSize(width: -94, height: -5))
        )
    }

    // MARK: - Following the sprite

    // The island places the name from the sprite's place: where it stands now and as big as it is now.
    func testNameFollowsAStrollingGrownSpriteUnderTheNotch() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let place = SpritePlace(
            home: CGPoint(x: -60, y: -30),
            size: 64,
            growth: 1.4,
            headroom: 110,
            stroll: GrassSpriteStroll(
                seed: "followed",
                clock: StrollClock(runningSince: start),
                room: GrassSpriteStroll.Area(x: -20...20, y: -8...8),
                reduceMotion: false
            )
        )
        var anchors = Set<[CGFloat]>()

        for date in stride(from: 0, through: 3600, by: 0.5).map(start.addingTimeInterval) {
            let spot = place.position(at: date)
            let label = position(.notch, spriteX: spot.x, spriteYOffset: spot.y, spriteSize: place.size(at: date))

            // 22pt up at the very least, there is always room for the name under the feet.
            XCTAssertEqual(label, SpriteNameLabelPosition(side: .below, offset: CGSize(width: spot.x, height: spot.y + 2)))
            anchors.insert([label.offset.width, label.offset.height])
        }
        XCTAssertGreaterThan(anchors.count, 1)
    }

    // Above a sprite at the back, the name would start 12pt from the top of the island: inside the notch.
    func testNotchIslandPutsTheNameUnderTheFeet() {
        XCTAssertEqual(
            position(.notch, spriteYOffset: -55),
            SpriteNameLabelPosition(side: .below, offset: CGSize(width: 40, height: -53))
        )
    }

    // The 17pt label takes 21pt with the gap on each side of it.
    func testNameUnderTheFeetNeedsRoomAboveTheBottomEdge() {
        XCTAssertEqual(position(.notch, spriteYOffset: -21).side, .below)
        XCTAssertNotEqual(position(.notch, spriteYOffset: -20).side, .below)
    }

    func testFrontSpriteShowsItsNameBesideItTowardTheMiddle() {
        XCTAssertEqual(
            position(.notch, spriteX: -120, spriteYOffset: -5),
            SpriteNameLabelPosition(side: .right, offset: CGSize(width: -86, height: -5))
        )
        XCTAssertEqual(
            position(.notch, spriteX: 120, spriteYOffset: -5),
            SpriteNameLabelPosition(side: .left, offset: CGSize(width: 86, height: -5))
        )
    }

    func testNotchIslandKeepsTheNameBetweenTheNotchAndTheBottomEdge() {
        for (spriteSize, panelScale) in [(CGFloat(64), CGFloat(1)), (72, 1.25)] {
            let labelHeight = SpriteNameLabelPosition.labelHeight(panelScale: panelScale)
            for spriteYOffset in spriteYOffsets {
                let position = position(
                    .notch,
                    spriteYOffset: spriteYOffset,
                    spriteSize: spriteSize,
                    labelHeight: labelHeight
                )
                // Both measured up from the island's bottom edge.
                let bottom = position.side == .below ? -position.offset.height - labelHeight : -position.offset.height
                let top = bottom + labelHeight

                XCTAssertGreaterThanOrEqual(bottom, SpriteNameLabelPosition.gap, "y \(spriteYOffset)")
                XCTAssertLessThanOrEqual(top, islandHeight * panelScale - notchHeight, "y \(spriteYOffset)")
            }
        }
    }

    // Rendered for real: the label has to hang from the point it is given, and fit the room kept for it.
    func testNameLabelHangsFromItsAnchor() throws {
        let canvas = CGSize(width: 240, height: 100)

        func paintedBounds(_ position: SpriteNameLabelPosition, panelScale: CGFloat = 1) throws -> CGRect {
            let view = ZStack(alignment: .bottom) {
                Color.clear
                SpriteNameLabel(name: "billing-fix", position: position)
            }
            .frame(width: canvas.width, height: canvas.height)
            .environment(\.panelScale, panelScale)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))

            var bounds = CGRect.null
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 {
                    bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
            return try XCTUnwrap(bounds.isNull ? nil : bounds)
        }

        // The anchor of each: 40pt up from the bottom edge, 20pt right of the middle.
        let offset = CGSize(width: 20, height: -40)
        let above = try paintedBounds(SpriteNameLabelPosition(side: .above, offset: offset))
        let below = try paintedBounds(SpriteNameLabelPosition(side: .below, offset: offset))
        let left = try paintedBounds(SpriteNameLabelPosition(side: .left, offset: offset))
        let right = try paintedBounds(SpriteNameLabelPosition(side: .right, offset: offset))

        XCTAssertEqual(above.maxY, 60, accuracy: 1)
        XCTAssertEqual(above.midX, 140, accuracy: 1)
        XCTAssertEqual(below.minY, 60, accuracy: 1)
        XCTAssertEqual(below.midX, 140, accuracy: 1)
        XCTAssertEqual(left.maxX, 140, accuracy: 1)
        XCTAssertEqual(left.maxY, 60, accuracy: 1)
        XCTAssertEqual(right.minX, 140, accuracy: 1)
        XCTAssertEqual(right.maxY, 60, accuracy: 1)

        XCTAssertLessThanOrEqual(below.height, labelHeight)
        let enlarged = try paintedBounds(SpriteNameLabelPosition(side: .below, offset: offset), panelScale: 1.25)
        XCTAssertLessThanOrEqual(enlarged.height, SpriteNameLabelPosition.labelHeight(panelScale: 1.25))
    }

    // The floating window has header buttons over its island too; a name above a back sprite would hide under them.
    func testFloatingNameMovesUnderTheFeetWhenAboveWouldReachTheHeaderButtons() {
        let backSprite = SpriteNameLabelPosition.resolve(
            placement: .floating,
            spriteX: 0,
            spriteYOffset: -150,
            spriteSize: 64,
            labelHeight: 17,
            islandHeight: 240,
            ceiling: 40
        )
        XCTAssertEqual(backSprite.side, .below)

        let frontSprite = SpriteNameLabelPosition.resolve(
            placement: .floating,
            spriteX: 0,
            spriteYOffset: -20,
            spriteSize: 64,
            labelHeight: 17,
            islandHeight: 240,
            ceiling: 40
        )
        XCTAssertEqual(frontSprite.side, .above)
    }
}
