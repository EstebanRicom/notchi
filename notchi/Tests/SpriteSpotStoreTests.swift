import XCTest
@testable import notchi

@MainActor
final class SpriteSpotStoreTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private let island = CGSize(width: 402, height: 150)
    private let ceiling: CGFloat = 40

    override func setUp() {
        super.setUp()
        suiteName = "SpriteSpotStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    private func grass(for island: CGSize, count: Int = 1) -> GrassSpriteStroll.Area {
        let size = SpriteLayout.spriteSize(panelScale: 1, crowdScale: SpriteLayout.crowdScale(count: count))
        return SpriteLayout.grass(islandSize: island, ceiling: ceiling, spriteSize: size)
    }

    private func places(_ sessions: [SessionData], store: SpriteSpotStore, island: CGSize? = nil) -> [String: SpritePlace] {
        SpriteLayout.places(
            for: sessions,
            islandSize: island ?? self.island,
            ceiling: ceiling,
            panelScale: 1,
            reduceMotion: true,
            spots: store
        )
    }

    func testADroppedSpriteStandsWhereItWasLetGo() {
        let store = SpriteSpotStore(defaults: defaults)
        let session = SessionData(sessionId: "dropped", provider: .claude, cwd: "/tmp/a")
        let feet = CGPoint(x: -80, y: -30)

        store.drop(session, feet: feet, on: grass(for: island))

        let home = places([session], store: store)[session.id]?.home
        XCTAssertEqual(home?.x ?? .nan, feet.x, accuracy: 0.01)
        XCTAssertEqual(home?.y ?? .nan, feet.y, accuracy: 0.01)
    }

    func testADropOffTheGrassLandsOnItsEdge() {
        let store = SpriteSpotStore(defaults: defaults)
        let session = SessionData(sessionId: "far", provider: .claude, cwd: "/tmp/a")
        let grass = grass(for: island)

        store.drop(session, feet: CGPoint(x: 9_999, y: 9_999), on: grass)

        let home = places([session], store: store)[session.id]?.home
        XCTAssertEqual(home?.x ?? .nan, grass.x.upperBound, accuracy: 0.01)
        XCTAssertEqual(home?.y ?? .nan, grass.y.upperBound, accuracy: 0.01)
    }

    func testTheSpotKeepsItsShareOfTheGrassOnABiggerIsland() {
        let store = SpriteSpotStore(defaults: defaults)
        let session = SessionData(sessionId: "resized", provider: .claude, cwd: "/tmp/a")
        let small = grass(for: island)
        store.drop(session, feet: CGPoint(x: small.x.lowerBound + (small.x.upperBound - small.x.lowerBound) / 4, y: small.y.lowerBound), on: small)

        let bigIsland = CGSize(width: 600, height: 260)
        let big = grass(for: bigIsland)
        let home = places([session], store: store, island: bigIsland)[session.id]?.home

        XCTAssertEqual(home?.x ?? .nan, big.x.lowerBound + (big.x.upperBound - big.x.lowerBound) / 4, accuracy: 0.01)
        XCTAssertEqual(home?.y ?? .nan, big.y.lowerBound, accuracy: 0.01)
    }

    func testTheSpotSurvivesARestartAndFollowsTheNameToANewSessionId() {
        let session = SessionData(sessionId: "before", provider: .claude, cwd: "/tmp/a")
        session.updateClaudeSessionName("granja")
        SpriteSpotStore(defaults: defaults).drop(session, feet: CGPoint(x: 50, y: -20), on: grass(for: island))

        let reopened = SessionData(sessionId: "after", provider: .claude, cwd: "/tmp/a")
        reopened.updateClaudeSessionName("granja")
        let store = SpriteSpotStore(defaults: defaults)

        XCTAssertNotNil(store.spot(for: session))
        XCTAssertEqual(store.spot(for: reopened), store.spot(for: session))
    }

    func testAnotherUnnamedSessionInTheSameFolderKeepsItsOwnSpot() {
        let store = SpriteSpotStore(defaults: defaults)
        let moved = SessionData(sessionId: "moved", provider: .claude, cwd: "/tmp/a")
        let other = SessionData(sessionId: "other", provider: .claude, cwd: "/tmp/a")

        store.drop(moved, feet: CGPoint(x: 50, y: -20), on: grass(for: island))

        XCTAssertNil(store.spot(for: other))
    }

    func testTheHeldSpriteHangsAtThePointerAboveTheRestWhoDoNotMakeRoomForIt() throws {
        let store = SpriteSpotStore(defaults: defaults)
        let held = SessionData(sessionId: "held", provider: .claude, cwd: "/tmp/a")
        let other = SessionData(sessionId: "other", provider: .claude, cwd: "/tmp/b")
        let alone = try XCTUnwrap(places([other], store: store)[other.id]?.home)

        store.hold(held, feet: alone)
        let both = places([held, other], store: store)

        let heldPlace = try XCTUnwrap(both[held.id])
        XCTAssertTrue(heldPlace.isHeld)
        XCTAssertFalse(heldPlace.stroll.isActive)
        XCTAssertEqual(heldPlace.home, alone)
        XCTAssertFalse(try XCTUnwrap(both[other.id]).isHeld)
        XCTAssertEqual(both[other.id]?.home, alone)
    }

    func testAHeldSpriteStaysInsideTheIsland() {
        let store = SpriteSpotStore(defaults: defaults)
        let session = SessionData(sessionId: "held", provider: .claude, cwd: "/tmp/a")

        store.hold(session, feet: CGPoint(x: -9_999, y: -9_999))

        XCTAssertEqual(places([session], store: store)[session.id]?.home, CGPoint(x: -island.width / 2, y: -island.height))
    }

    func testReleasingWithoutADropLeavesTheSpriteWhereItWas() {
        let store = SpriteSpotStore(defaults: defaults)
        let session = SessionData(sessionId: "cancelled", provider: .claude, cwd: "/tmp/a")
        let before = places([session], store: store)[session.id]?.home

        store.hold(session, feet: CGPoint(x: 100, y: -60))
        store.release()

        XCTAssertNil(store.held)
        XCTAssertNil(store.spot(for: session))
        XCTAssertEqual(places([session], store: store)[session.id]?.home, before)
    }

    func testSpotsNobodyMovedFor60DaysAreDropped() {
        let session = SessionData(sessionId: "old", provider: .claude, cwd: "/tmp/a")
        let dropped = Date(timeIntervalSinceReferenceDate: 1_000_000)
        SpriteSpotStore(defaults: defaults, now: { dropped }).drop(session, feet: .zero, on: grass(for: island))

        XCTAssertNotNil(SpriteSpotStore(defaults: defaults, now: { dropped.addingTimeInterval(60) }).spot(for: session))
        let later = dropped.addingTimeInterval(SpriteSpotStore.retention + 1)
        XCTAssertNil(SpriteSpotStore(defaults: defaults, now: { later }).spot(for: session))
    }

    // MARK: - Struggling

    private func struggle(over seconds: Double, seed: String = "held") -> [SpriteStruggle] {
        stride(from: 0.0, to: seconds, by: 1.0 / 60).map { SpriteStruggle.at($0, seed: seed) }
    }

    func testItStartsFromHangingStillAndThrashesRightAway() {
        XCTAssertEqual(SpriteStruggle.at(0, seed: "held"), .still)
        let firstHalfSecond = struggle(over: 0.5)

        XCTAssertGreaterThan(firstHalfSecond.map { abs($0.degrees) }.max()!, 10)
    }

    func testItThrashesInBurstsAndHangsAlmostStillBetweenThem() {
        let poses = struggle(over: 10)
        let thrashing = poses.filter { abs($0.degrees) > 10 }.count
        let settled = poses.filter { abs($0.degrees) < 1.5 }.count

        XCTAssertGreaterThan(thrashing, poses.count / 5)
        XCTAssertGreaterThan(settled, poses.count / 20)
    }

    func testItsJerksGoBothWaysAndStayInBounds() {
        let poses = struggle(over: 10)

        XCTAssertGreaterThan(poses.map(\.degrees).max()!, 10)
        XCTAssertLessThan(poses.map(\.degrees).min()!, -10)
        for pose in poses {
            XCTAssertLessThanOrEqual(abs(pose.degrees), 24)
            XCTAssertLessThanOrEqual(abs(pose.xOffset), 3)
            XCTAssertTrue((0...2).contains(pose.yOffset))
            XCTAssertTrue((1...1.07).contains(pose.stretch))
        }
    }

    func testEachSpriteStrugglesItsOwnWayAndTheSameOnEveryFrame() {
        XCTAssertEqual(struggle(over: 3, seed: "a"), struggle(over: 3, seed: "a"))
        XCTAssertNotEqual(struggle(over: 3, seed: "a"), struggle(over: 3, seed: "b"))
    }

    func testHoldingKeepsWhenItWasPickedUpAsItMoves() throws {
        var clock = Date(timeIntervalSinceReferenceDate: 1_000)
        let store = SpriteSpotStore(defaults: defaults, now: { clock })
        let session = SessionData(sessionId: "held", provider: .claude, cwd: "/tmp/a")

        store.hold(session, feet: .zero)
        clock.addTimeInterval(2)
        store.hold(session, feet: CGPoint(x: 30, y: -10))

        XCTAssertEqual(try XCTUnwrap(store.held).since, Date(timeIntervalSinceReferenceDate: 1_000))
        XCTAssertEqual(places([session], store: store)[session.id]?.heldSince, Date(timeIntervalSinceReferenceDate: 1_000))
    }
}
