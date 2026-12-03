import SwiftUI

enum SpriteLayout {
    static let size: CGFloat = 64
    static let enlargedSpriteScale: CGFloat = 1.125

    static func spriteScale(panelScale: CGFloat) -> CGFloat {
        panelScale > 1 ? enlargedSpriteScale : 1
    }
    static let usableWidthFraction: CGFloat = 0.8
    static let leftMarginFraction: CGFloat = 0.1

    static func xOffset(xPosition: CGFloat, totalWidth: CGFloat) -> CGFloat {
        let usableWidth = totalWidth * usableWidthFraction
        let leftMargin = totalWidth * leftMarginFraction
        return leftMargin + (xPosition * usableWidth) - (totalWidth / 2)
    }

    static func depthSorted(_ sessions: [SessionData]) -> [SessionData] {
        sessions.sorted { $0.spriteYOffset < $1.spriteYOffset }
    }
}

/// Where the island is shown, which decides where a hovered sprite's name goes. In the notch the island's
/// top edge is the screen's, behind the notch and the header buttons, so a name can't be drawn high on it;
/// a floating island has that room. How far below its top edge the sprites themselves stay is the ceiling
/// each host passes.
enum IslandPlacement {
    case notch
    case floating
}

private struct IslandPlacementKey: EnvironmentKey {
    static let defaultValue: IslandPlacement = .notch
}

extension EnvironmentValues {
    var islandPlacement: IslandPlacement {
        get { self[IslandPlacementKey.self] }
        set { self[IslandPlacementKey.self] = newValue }
    }
}

/// Where a hovered sprite's name is drawn. `offset` runs from the middle of the island's bottom edge to the
/// point of the label that `anchor` names, so the label never has to be measured to be placed.
struct SpriteNameLabelPosition: Equatable {
    enum Side {
        case above, below, left, right
    }

    let side: Side
    let offset: CGSize

    static let gap: CGFloat = 2
    private static let baseLabelHeight: CGFloat = 17

    /// The room the label's single line takes; its text follows the panel's font scale.
    static func labelHeight(panelScale: CGFloat) -> CGFloat {
        baseLabelHeight * PanelTypography.fontScale(panelScale: panelScale)
    }

    var anchor: Alignment {
        switch side {
        case .above: .bottom
        case .below: .top
        case .left: .bottomTrailing
        case .right: .bottomLeading
        }
    }

    /// `spriteX` is the sprite's center from the island's center, and `spriteYOffset` its feet from the
    /// island's bottom edge (negative is up), both where it stands now. `spriteSize` is the size it is drawn
    /// at now, so a sprite that has grown from its feet moves a name over it up and a name beside it outward.
    static func resolve(
        placement: IslandPlacement,
        spriteX: CGFloat,
        spriteYOffset: CGFloat,
        spriteSize: CGFloat,
        labelHeight: CGFloat,
        islandHeight: CGFloat = .infinity,
        ceiling: CGFloat = 0
    ) -> SpriteNameLabelPosition {
        switch placement {
        case .floating:
            // Above the sprite, unless that would run into the header buttons over the island's top:
            // then it goes under the feet, as in the notch.
            let labelTop = islandHeight + spriteYOffset - spriteSize - gap - labelHeight
            if labelTop >= ceiling {
                return SpriteNameLabelPosition(
                    side: .above,
                    offset: CGSize(width: spriteX, height: spriteYOffset - spriteSize - gap)
                )
            }
            return underOrBeside(spriteX: spriteX, spriteYOffset: spriteYOffset, spriteSize: spriteSize, labelHeight: labelHeight)
        case .notch:
            return underOrBeside(spriteX: spriteX, spriteYOffset: spriteYOffset, spriteSize: spriteSize, labelHeight: labelHeight)
        }
    }

    private static func underOrBeside(
        spriteX: CGFloat,
        spriteYOffset: CGFloat,
        spriteSize: CGFloat,
        labelHeight: CGFloat
    ) -> SpriteNameLabelPosition {
        // Above a sprite at the back of the island is the header (the notch, or the window's buttons),
        // so the name goes under its feet.
        if -spriteYOffset >= labelHeight + gap * 2 {
            return SpriteNameLabelPosition(
                side: .below,
                offset: CGSize(width: spriteX, height: spriteYOffset + gap)
            )
        }
        // A sprite at the front stands too close to the island's bottom edge, which clips. Its name
        // goes beside it at foot height, toward the middle, where there is more island to fit it.
        let reach = spriteSize / 2 + gap
        return spriteX < 0
            ? SpriteNameLabelPosition(side: .right, offset: CGSize(width: spriteX + reach, height: spriteYOffset))
            : SpriteNameLabelPosition(side: .left, offset: CGSize(width: spriteX - reach, height: spriteYOffset))
    }
}

/// Places each session's subagents as minis around its sprite.
enum SubagentLayout {
    static let scale: CGFloat = 0.5
    static let visibleLimit = 3
    /// Minis stand slightly in front of their parent.
    static let forwardOffset: CGFloat = 3

    // All in full-size sprite widths.
    /// Distances from the parent's center, in order of preference; positive ones point at the island's middle.
    private static let slots: [CGFloat] = [0.6, -0.6, 1.1, -1.1, 1.6, -1.6]
    private static let clearanceFromSprites: CGFloat = 0.55
    private static let clearanceFromMinis: CGFloat = 0.45

    /// Each session's mini positions relative to its own sprite. Minis take spots clear of every
    /// other sprite and mini first, and only overlap one when the island is too crowded.
    static func xOffsets(
        for sessions: [(xPosition: CGFloat, subagentCount: Int)],
        spriteSize: CGFloat,
        islandWidth: CGFloat,
        hiddenEdgeWidth: CGFloat
    ) -> [[CGFloat]] {
        xOffsets(
            forParentsAt: sessions.map {
                (x: SpriteLayout.xOffset(xPosition: $0.xPosition, totalWidth: islandWidth), subagentCount: $0.subagentCount)
            },
            spriteSize: spriteSize,
            islandWidth: islandWidth,
            hiddenEdgeWidth: hiddenEdgeWidth
        )
    }

    /// The same, for parents standing `x` from the island's middle: where they stand now, not where
    /// `SessionData` first placed them.
    static func xOffsets(
        forParentsAt parents: [(x: CGFloat, subagentCount: Int)],
        spriteSize: CGFloat,
        islandWidth: CGFloat,
        hiddenEdgeWidth: CGFloat
    ) -> [[CGFloat]] {
        let sessions = parents
        let middle = islandWidth / 2
        let edgeInset = hiddenEdgeWidth + spriteSize * scale / 2
        let sprites = parents.map { middle + $0.x }
        var minis: [CGFloat] = []

        return zip(sessions, sprites).map { session, parent in
            let towardMiddle: CGFloat = parent < middle ? 1 : -1
            let spots = slots
                .map { parent + $0 * towardMiddle * spriteSize }
                .filter { (edgeInset...(islandWidth - edgeInset)).contains($0) }
            let isClear = { (spot: CGFloat) in
                sprites.allSatisfy { abs($0 - spot) >= clearanceFromSprites * spriteSize }
                    && minis.allSatisfy { abs($0 - spot) >= clearanceFromMinis * spriteSize }
            }
            let placed = (spots.filter(isClear) + spots.filter { !isClear($0) })
                .prefix(min(session.subagentCount, visibleLimit))
            minis += placed
            return placed.map { $0 - parent }
        }
    }
}

struct IslandBackgroundView: View {
    let background: IslandBackground
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isAnimationPaused) private var isAnimationPaused

    var body: some View {
        GeometryReader { geometry in
            if background == .automatic {
                AutomaticIslandBackgroundView()
            } else if background == .water {
                TimelineView(.animation(minimumInterval: 1 / WaterAnimation.framesPerSecond, paused: reduceMotion || isAnimationPaused)) { timeline in
                    let frame = WaterAnimation.frameIndex(at: timeline.date, reduceMotion: reduceMotion)
                    Rectangle().fill(tilePaint(assetName: WaterAnimation.assetName(frame: frame)))
                }
            } else if background == .ground {
                ground(for: geometry.size)
            } else {
                Rectangle().fill(grassPaint(for: geometry.size))
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func ground(for size: CGSize) -> some View {
        let craterSize = floor(min(64, size.width * 0.24, size.height * 0.55) / 2) * 2
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(tilePaint(assetName: background.assetName))
            // Place two landmarks independently of the repeating terrain.
            ForEach(0..<2) { index in
                Image("IslandCrater")
                    .resizable()
                    .interpolation(.none)
                    .frame(width: craterSize, height: craterSize)
                    .position(
                        x: (size.width * (index == 0 ? 0.25 : 0.75)).rounded(),
                        y: (size.height * (index == 0 ? 0.4 : 0.65)).rounded()
                    )
            }
        }
        // Apply the panel fade once to the complete surface, not to each overlapping layer.
        .compositingGroup()
    }

    private func tilePaint(assetName: String) -> ImagePaint {
        ImagePaint(image: Image(assetName).interpolation(.none), scale: 2)
    }

    private func grassPaint(for size: CGSize) -> ImagePaint {
        let scale = max(80 / 512.0, size.height / 512)
        let drawnSize = 512 * scale
        let width = min(1, 80 / drawnSize)
        let height = min(1, size.height / drawnSize)
        // Preserve the original grassland's 80pt aspect-fill crop.
        return ImagePaint(
            image: Image("GrassIsland"),
            sourceRect: CGRect(x: (1 - width) / 2, y: (1 - height) / 2, width: width, height: height),
            scale: scale
        )
    }
}

private struct AutomaticIslandBackgroundView: View {
    private let rotation = IslandBackgroundRotation.shared

    var body: some View {
        let cycle = rotation.cycle
        TimelineView(.periodic(from: cycle.startedAt, by: IslandBackgroundCycle.interval)) { timeline in
            IslandBackgroundView(background: cycle.background(at: timeline.date))
        }
    }
}

// MARK: - Visual layer (placed in .background, no interaction)

struct GrassIslandView: View {
    @AppStorage(AppSettings.islandBackgroundKey) private var backgroundRaw = IslandBackground.grassland.rawValue

    let sessions: [SessionData]
    /// How far below its top edge the island's sprites must stay, however much they have grown:
    /// whatever its host hangs over the grass there, like the header buttons of the notch panel and
    /// of the floating window. An island with its top to itself has none.
    var ceiling: CGFloat = 0
    var selectedSessionId: String?
    var hoveredSessionId: String?
    var handoffSessionId: String?
    var handoffProgress: CGFloat = 1
    var isHandoffCollapsing = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isAnimationPaused) private var isAnimationPaused
    @Environment(\.panelScale) private var panelScale
    @Environment(\.islandPlacement) private var islandPlacement

    var body: some View {
        GeometryReader { geometry in
            let places = SpriteLayout.places(
                for: sessions,
                islandSize: geometry.size,
                ceiling: ceiling,
                panelScale: panelScale,
                reduceMotion: reduceMotion
            )
            ZStack(alignment: .bottom) {
                IslandBackgroundView(background: IslandBackground.resolve(backgroundRaw))
                    .frame(width: geometry.size.width, height: geometry.size.height)

                if !sessions.isEmpty {
                    // Whoever stands nearer is drawn in front, and a strolling sprite changes that.
                    TimelineView(.animation(minimumInterval: SpriteLayout.followInterval, paused: isAnimationPaused || !places.values.contains { $0.stroll.isActive || $0.isHeld })) { timeline in
                        ZStack(alignment: .bottom) {
                            ForEach(SpriteLayout.depthSorted(sessions)) { session in
                                if let place = places[session.id] {
                                    let appearance = SessionAppearance(session: session)
                                    GrassSpriteView(
                                        state: appearance.spriteState(for: session),
                                        sessionId: session.id,
                                        place: place,
                                        glowOpacity: glowOpacity(for: session.id),
                                        hueRotation: appearance.spriteHueRotation(for: session)
                                    )
                                    .opacity(spriteOpacity(for: session.id))
                                    .blur(radius: spriteBlur(for: session.id))
                                    .animation(reduceMotion ? nil : SpriteLayout.rearrangeAnimation, value: place.arrangement)
                                    .zIndex(place.isHeld ? .greatestFiniteMagnitude : place.position(at: timeline.date).y)
                                }
                            }

                            // Above every full-size sprite, so a neighbor never hides a mini. Minis stand around
                            // their parent wherever it is now, strolling or held, and look like it.
                            let miniOffsets = miniOffsets(for: sessions, places: places, islandWidth: geometry.size.width)
                            ForEach(sessions) { session in
                                if let place = places[session.id], let xOffsets = miniOffsets[session.id], !xOffsets.isEmpty {
                                    let spot = place.position(at: timeline.date)
                                    SubagentSprites(
                                        session: session,
                                        appearance: SessionAppearance(session: session),
                                        xOffsets: xOffsets,
                                        size: place.size * SubagentLayout.scale
                                    )
                                    .offset(x: spot.x, y: spot.y + SubagentLayout.forwardOffset)
                                    .opacity(spriteOpacity(for: session.id))
                                    .blur(radius: spriteBlur(for: session.id))
                                    .zIndex(.greatestFiniteMagnitude)
                                }
                            }
                        }
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottom)
                    }
                }

                if let hovered = sessions.first(where: { $0.id == hoveredSessionId }), let place = places[hovered.id] {
                    // Follows a strolling sprite at the same rate as its tap target.
                    TimelineView(.animation(minimumInterval: SpriteLayout.followInterval, paused: isAnimationPaused || !(place.stroll.isActive || place.isHeld))) { timeline in
                        let spot = place.position(at: timeline.date)
                        SpriteNameLabel(
                            name: Self.hoverLabel(for: hovered),
                            position: SpriteNameLabelPosition.resolve(
                                placement: islandPlacement,
                                spriteX: spot.x,
                                spriteYOffset: spot.y,
                                spriteSize: place.size(at: timeline.date),
                                labelHeight: SpriteNameLabelPosition.labelHeight(panelScale: panelScale),
                                islandHeight: geometry.size.height,
                                ceiling: ceiling
                            )
                        )
                        // Eases along with its sprite when that grows or is moved to a new spot.
                        .animation(reduceMotion ? nil : SpriteGrowth.animation, value: place.growth)
                        .animation(reduceMotion ? nil : SpriteLayout.rearrangeAnimation, value: place.arrangement)
                        // Another sprite's label starts at that sprite instead of gliding over from this one.
                        .id(hovered.id)
                    }
                    .transition(.opacity)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottom)
        }
        .clipped()
        .allowsHitTesting(false)
    }

    /// The name shown by a hovered sprite: its Claude Code session name, else its folder.
    static func hoverLabel(for session: SessionData) -> String {
        session.claudeSessionName ?? session.projectName
    }

    /// Each session's mini positions around where its sprite stands, by session id.
    private func miniOffsets(for sessions: [SessionData], places: [String: SpritePlace], islandWidth: CGFloat) -> [String: [CGFloat]] {
        let parents = sessions.compactMap { session in places[session.id].map { (session, $0) } }
        guard let size = parents.first?.1.size else { return [:] }
        let offsets = SubagentLayout.xOffsets(
            forParentsAt: parents.map { (x: $0.1.home.x, subagentCount: $0.0.subagents.count) },
            spriteSize: size,
            islandWidth: islandWidth,
            // In the notch the island runs under the panel's side padding, which the notch shape cuts off.
            hiddenEdgeWidth: islandPlacement == .notch ? NotchConstants.expandedPanelHorizontalPadding / 2 : 0
        )
        return Dictionary(uniqueKeysWithValues: zip(parents.map(\.0.id), offsets))
    }

    private func glowOpacity(for sessionId: String) -> Double {
        if sessionId == selectedSessionId { return 0.7 }
        if sessionId == hoveredSessionId { return 0.3 }
        return 0
    }

    private func spriteOpacity(for sessionId: String) -> Double {
        guard sessionId == handoffSessionId else { return 1 }
        return SpriteHandoffVisuals.opacity(
            for: handoffProgress,
            isSource: isHandoffCollapsing
        )
    }

    private func spriteBlur(for sessionId: String) -> CGFloat {
        guard sessionId == handoffSessionId else { return 0 }
        return SpriteHandoffVisuals.blur(
            for: handoffProgress,
            isSource: isHandoffCollapsing
        )
    }

}

/// Names the hovered sprite, so a sprite can be matched to its session without opening it.
struct SpriteNameLabel: View {
    let name: String
    let position: SpriteNameLabelPosition

    var body: some View {
        Text(name)
            .panelFont(size: 10, weight: .semibold)
            .foregroundColor(.white)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.black.opacity(0.75), in: Capsule())
            .fixedSize()
            // No size of its own, so the label hangs from the one point `position` pins.
            .frame(width: 0, height: 0, alignment: position.anchor)
            .offset(position.offset)
    }
}

/// The "+N" marker for sessions the island leaves out; it sits in an overlay so its tooltip can receive hover.
struct IslandHiddenSessionsBadge: View {
    let count: Int

    static func tooltip(count: Int, bundle: Bundle = .main) -> String {
        String(localized: "+\(count) sessions", bundle: bundle)
    }

    var body: some View {
        IslandCountBadge(count: count, fontSize: 10)
            .help(Self.tooltip(count: count))
    }
}

private struct IslandCountBadge: View {
    let count: Int
    let fontSize: CGFloat

    var body: some View {
        Text(verbatim: "+\(count)")
            .panelFont(size: fontSize, weight: .bold, design: .rounded)
            .foregroundColor(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.black.opacity(0.45), in: Capsule())
    }
}

// MARK: - Interaction layer (placed in .overlay for reliable hit testing)

struct GrassTapOverlay: View {
    let sessions: [SessionData]
    var ceiling: CGFloat = 0
    @Binding var hoveredSessionId: String?
    var handoffSessionId: String?
    var handoffProgress: CGFloat = 1
    var isHandoffCollapsing = false
    var onSelectSession: ((String) -> Void)?
    var spots: SpriteSpotStore = .shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isAnimationPaused) private var isAnimationPaused
    @Environment(\.panelScale) private var panelScale
    /// Where the held sprite's feet were when it was picked up.
    @State private var dragStart: CGPoint?

    var body: some View {
        GeometryReader { geometry in
            // The same places the island draws its sprites at, so each target covers its sprite.
            let places = SpriteLayout.places(
                for: sessions,
                islandSize: geometry.size,
                ceiling: ceiling,
                panelScale: panelScale,
                reduceMotion: reduceMotion
            )
            ZStack(alignment: .bottom) {
                Color.clear

                if !sessions.isEmpty {
                    // Each target follows its sprite's stroll and growth, and the nearer sprite's target is the one on top.
                    TimelineView(.animation(minimumInterval: SpriteLayout.followInterval, paused: isAnimationPaused || !places.values.contains { $0.stroll.isActive || $0.isHeld })) { timeline in
                        ZStack(alignment: .bottom) {
                            ForEach(SpriteLayout.depthSorted(sessions)) { session in
                                if shouldAllowInteraction(for: session.id), let place = places[session.id] {
                                    let position = place.position(at: timeline.date)
                                    SpriteTapTarget(
                                        session: session,
                                        size: place.size(at: timeline.date),
                                        hoveredSessionId: $hoveredSessionId,
                                        onTap: { onSelectSession?(session.id) },
                                        onDrag: { translation, isFirst in
                                            if isFirst { dragStart = place.position(at: .now) }
                                            let start = dragStart ?? place.home
                                            spots.hold(session, feet: CGPoint(x: start.x + translation.width, y: start.y + translation.height))
                                        },
                                        onDrop: { translation in
                                            let start = dragStart ?? place.home
                                            dragStart = nil
                                            let size = SpriteLayout.spriteSize(panelScale: panelScale, crowdScale: SpriteLayout.crowdScale(count: sessions.count))
                                            spots.drop(
                                                session,
                                                feet: CGPoint(x: start.x + translation.width, y: start.y + translation.height),
                                                on: SpriteLayout.grass(islandSize: geometry.size, ceiling: ceiling, spriteSize: size)
                                            )
                                        }
                                    )
                                    .offset(x: position.x, y: position.y)
                                    .animation(reduceMotion ? nil : SpriteLayout.rearrangeAnimation, value: place.arrangement)
                                    .zIndex(place.isHeld ? .greatestFiniteMagnitude : position.y)
                                }
                            }
                        }
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottom)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottom)
        }
    }

    private func shouldAllowInteraction(for sessionId: String) -> Bool {
        guard sessionId == handoffSessionId else { return true }
        return SpriteHandoffVisuals.isInteractive(
            for: handoffProgress,
            isCollapsing: isHandoffCollapsing
        )
    }
}

// MARK: - Private views

private struct SpriteTapTarget: View {
    let session: SessionData
    let size: CGFloat
    @Binding var hoveredSessionId: String?
    var onTap: (() -> Void)?
    /// How far the pointer has moved the sprite since it was picked up, and whether this is the first move.
    var onDrag: ((CGSize, Bool) -> Void)?
    var onDrop: ((CGSize) -> Void)?

    @State private var tapScale: CGFloat = 1.0
    /// Set while the sprite is dragged and a moment after, so letting go doesn't also open its session.
    @State private var isDragging = false

    var body: some View {
        Button(action: handleTap) {
            Color.clear
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(NoHighlightButtonStyle())
        // Global, because the target moves along with the sprite it is dragging.
        .simultaneousGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .onChanged { value in
                    let isFirst = !isDragging
                    isDragging = true
                    onDrag?(value.translation, isFirst)
                }
                .onEnded { value in
                    onDrop?(value.translation)
                    Task {
                        try? await Task.sleep(for: .milliseconds(250))
                        isDragging = false
                    }
                }
        )
        .contextMenu {
            SessionColorMenu(session: session)
            SessionPetMenu(session: session)
        }
        .onHover { hovering in
            if hovering {
                hoveredSessionId = session.id
            } else if hoveredSessionId == session.id {
                hoveredSessionId = nil
            }
        }
        .scaleEffect(tapScale)
    }

    private func handleTap() {
        guard !isDragging else { return }
        withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { tapScale = 1.15 }
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) { tapScale = 1.0 }
        }
        onTap?()
    }
}

struct GrassSpriteMotion {
    let state: NotchiState
    let reduceMotion: Bool

    static let sobTrembleAmplitude: CGFloat = 0.3

    var bobAmplitude: CGFloat {
        guard !reduceMotion, state.bobAmplitude > 0 else { return 0 }
        return state.task == .working ? 1.5 : 1
    }

    var swayAmplitude: Double {
        guard !reduceMotion else { return 0 }
        return (state.task == .sleeping || state.task == .compacting) ? 0 : state.swayAmplitude
    }

    var trembleAmplitude: CGFloat {
        guard !reduceMotion, state.emotion == .sob else { return 0 }
        return Self.sobTrembleAmplitude
    }

    var isAnimating: Bool {
        bobAmplitude > 0 || swayAmplitude > 0 || trembleAmplitude > 0
    }

    var frameInterval: Double { 1.0 / 30 }

    var bobDuration: Double {
        state.task == .working ? 1.0 : state.bobDuration
    }
}

/// A session's running subagents as minis, positioned relative to its sprite.
private struct SubagentSprites: View {
    let session: SessionData
    /// The parent's look: its minis are the same animal in the same color.
    let appearance: SessionAppearance
    let xOffsets: [CGFloat]
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let badgeFontSize: CGFloat = 8
    private static let animation = Animation.spring(response: 0.4, dampingFraction: 0.75)

    var body: some View {
        let subagents = session.activeSubagents
        let hiddenCount = subagents.count - xOffsets.count

        ZStack(alignment: .bottom) {
            ForEach(Array(zip(subagents, xOffsets)), id: \.0.id) { subagent, xOffset in
                GrassSpriteView(
                    state: NotchiState(task: subagent.task, spriteFamily: appearance.spriteFamily(for: session.provider)),
                    sessionId: subagent.id,
                    place: SpritePlace(
                        home: .zero,
                        size: size,
                        stroll: GrassSpriteStroll(
                            seed: subagent.id,
                            clock: session.strollClock,
                            room: GrassSpriteStroll.Area(x: 0...0, y: 0...0),
                            reduceMotion: true
                        )
                    ),
                    hueRotation: appearance.spriteHueRotation(for: session)
                )
                .offset(x: xOffset)
                // Scaling around the shared base makes a mini emerge from its parent and return to it.
                .transition(reduceMotion ? .opacity : .scale(scale: 0.1, anchor: .bottom).combined(with: .opacity))
            }

            if hiddenCount > 0, let lastOffset = xOffsets.last {
                IslandCountBadge(count: hiddenCount, fontSize: Self.badgeFontSize)
                    .fixedSize()
                    .offset(x: lastOffset, y: -size)
                    .transition(.opacity)
            }
        }
        .animation(Self.animation, value: subagents.map(\.id))
        .animation(Self.animation, value: xOffsets)
    }
}

private struct GrassSpriteView: View {
    let state: NotchiState
    let sessionId: String
    let place: SpritePlace
    var glowOpacity: Double = 0
    var hueRotation: Angle?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isAnimationPaused) private var isAnimationPaused
    @State private var mirroring = SpriteMirroring()

    private let swayDuration: Double = 2.0
    private let glowColor = Color(red: 0.4, green: 0.7, blue: 1.0)

    private func swayDegrees(at date: Date, amplitude: Double) -> Double {
        guard amplitude > 0 else { return 0 }
        let t = date.timeIntervalSinceReferenceDate
        let phase = (t / swayDuration).truncatingRemainder(dividingBy: 1.0)
        return sin(phase * .pi * 2) * amplitude
    }

    var body: some View {
        let motion = GrassSpriteMotion(state: state, reduceMotion: reduceMotion)
        let spriteSize = place.size
        return TimelineView(.animation(minimumInterval: motion.frameInterval, paused: isAnimationPaused || !(motion.isAnimating || place.stroll.isActive || place.isHeld))) { timeline in
            let pose = place.stroll.pose(at: timeline.date)
            let struggle = place.heldSince.map { reduceMotion ? .still : SpriteStruggle.at(timeline.date.timeIntervalSince($0), seed: sessionId) } ?? .still
            let presentation = mirroring.spriteSheetPresentation(
                state: state,
                seed: sessionId,
                at: timeline.date,
                facesLeft: pose.facesLeft
            )
            SpriteSheetView(
                spriteSheet: presentation.spriteSheetName,
                frameCount: state.frameCount,
                columns: state.columns,
                fps: state.animationFPS,
                animationStartDate: SpriteAnimationPhase.variedLoopAnchor(for: sessionId, spriteSheet: state.spriteSheetName),
                isMirrored: presentation.renderMirrored
            )
            .modifier(SpriteHueRotation(angle: hueRotation))
            .frame(width: spriteSize, height: spriteSize)
            .background(alignment: .bottom) {
                if glowOpacity > 0 {
                    Ellipse()
                        .fill(glowColor.opacity(glowOpacity))
                        .frame(
                            width: spriteSize * 0.85,
                            height: spriteSize * 0.25
                        )
                        .blur(radius: 8)
                        .offset(y: 4)
                }
            }
            // Grown from the feet, as far as fits where the sprite stands in this frame.
            .modifier(SpriteGrowthEffect(scale: place.growth(atDepth: place.home.y + pose.yOffset)))
            .rotationEffect(.degrees(swayDegrees(at: timeline.date, amplitude: motion.swayAmplitude)), anchor: .bottom)
            // Held up by its scruff, it pulls down and twists about the top of its head.
            .scaleEffect(x: 1 / sqrt(struggle.stretch), y: struggle.stretch, anchor: .top)
            .rotationEffect(.degrees(struggle.degrees), anchor: .top)
            .offset(
                x: pose.xOffset + struggle.xOffset + trembleOffset(at: timeline.date, amplitude: motion.trembleAmplitude),
                y: pose.yOffset + struggle.yOffset
                    + bobOffset(at: timeline.date, duration: motion.bobDuration, amplitude: motion.bobAmplitude)
                    - pose.hop
            )
        }
        // The fixed spot is an offset of its own, outside the clock, so a move to a new one can be animated.
        .offset(x: place.home.x, y: place.home.y)
        .spriteMirroring($mirroring, seed: sessionId, state: state)
    }
}
