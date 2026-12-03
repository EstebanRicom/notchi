import SwiftUI

/// The opened notch — island, session list and activity — laid out in a window of its own.
/// It shares the session store with the notch, so both always show the same sessions.
struct FloatingPanelContentView: View {
    let controller: FloatingPanelController
    var stateMachine: NotchiStateMachine = .shared
    var panelManager: NotchPanelManager = .shared
    var haptics: HapticService = .shared
    var animationVisibility: AnimationVisibility = .shared

    @ObservedObject private var updateManager = UpdateManager.shared
    @AppStorage(AppSettings.isMutedKey) private var isMuted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppSettings.showGrassIslandKey) private var showGrassIsland = true
    @State private var showingSettings = false
    @State private var settingsPath: [SettingsScreen] = []
    @State private var showingSessionActivity = false
    /// The subagent whose feed is open, as in the notch.
    @State private var openSubagentId: String?
    @State private var showingUsageDetail = false
    @State private var isActivityCollapsed = false
    @State private var hoveredSessionId: String?

    static let cornerRadius: CGFloat = 24
    static let horizontalInset: CGFloat = 19
    static let bottomInset: CGFloat = 12
    // Used when no screen geometry is known yet; close to a MacBook notch's height.
    static let fallbackHeaderHeight: CGFloat = 32
    // Grass on top of the band the notch gives its island, about 60% more of it. This window is where
    // six or seven sessions end up side by side, and the band alone leaves them a single crowded row.
    static let extraIslandHeight: CGFloat = 90
    private static let islandBadgeLeadingInset: CGFloat = 30
    private static let islandBadgeBottomInset: CGFloat = 6
    // Far enough in to sit inside the rounded corner.
    private static let resizeGripInset: CGFloat = 6
    // The content before the zoom, with its origin in the top-left corner.
    private static let contentSpace = "FloatingPanelContent"

    private var sessionStore: SessionStore {
        stateMachine.sessionStore
    }

    private var panelScale: CGFloat {
        panelManager.panelScale
    }

    // Keeping the notch's header height keeps the header and the list as they are in the notch.
    private var headerHeight: CGFloat {
        panelManager.notchSize.height > 0 ? panelManager.notchSize.height : Self.fallbackHeaderHeight
    }

    private var panelMode: ExpandedPanelMode {
        NotchContentView.panelMode(showGrassIsland: showGrassIsland, isActivityCollapsed: isActivityCollapsed)
    }

    private var contentWidth: CGFloat {
        NotchConstants.expandedPanelContentWidth * panelScale
    }

    private var contentHeight: CGFloat {
        NotchContentView.expandedPanelHeight(mode: panelMode, notchHeight: headerHeight) * panelScale
    }

    private var grassHeight: CGFloat {
        Self.islandHeight(headerHeight: headerHeight, panelScale: panelScale)
    }

    private var extraIslandHeight: CGFloat {
        Self.extraIslandHeight(mode: panelMode, panelScale: panelScale)
    }

    /// The island's band: the notch's own, from the top of the header down, and the extra grass under it.
    static func islandHeight(headerHeight: CGFloat, panelScale: CGFloat) -> CGFloat {
        (NotchConstants.expandedContentHeight(notchHeight: headerHeight) * 0.3 + headerHeight + extraIslandHeight)
            * panelScale
    }

    /// How far below its top edge this island's sprites must stay, standing and grown. The header's
    /// buttons hang over it as they do over the notch's, and a sprite reaching behind them would
    /// take their clicks: its tap target lies on top. There is no notch above this window to add.
    static func islandCeiling(panelScale: CGFloat) -> CGFloat {
        NotchContentView.islandCeiling(panelScale: panelScale)
    }

    /// With the island turned off in the settings there is no farm to make room for.
    static func extraIslandHeight(mode: ExpandedPanelMode, panelScale: CGFloat) -> CGFloat {
        mode == .compact ? 0 : extraIslandHeight * panelScale
    }

    /// The content's own height, before the zoom, which is what the window is sized from.
    static func contentHeight(mode: ExpandedPanelMode, headerHeight: CGFloat, panelScale: CGFloat) -> CGFloat {
        headerHeight * panelScale
            + extraIslandHeight(mode: mode, panelScale: panelScale)
            + NotchContentView.expandedPanelHeight(mode: mode, notchHeight: headerHeight) * panelScale
            + bottomInset
    }

    private var showsGrassIsland: Bool {
        NotchContentView.shouldShowGrassIsland(isExpanded: true, showingPanelSettings: showingSettings, mode: panelMode)
    }

    private var shouldShowBackButton: Bool {
        showingSettings ||
        (showingUsageDetail && panelMode != .islandOnly) ||
        (sessionStore.activeSessionCount >= 2 && showingSessionActivity)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(width: contentWidth, height: headerHeight * panelScale, alignment: .top)

            ExpandedPanelView(
                sessionStore: sessionStore,
                usageService: .shared,
                codexUsageService: .shared,
                devinUsageService: .shared,
                usageDetailProvider: nil,
                showingSettings: $showingSettings,
                settingsPath: $settingsPath,
                showingSessionActivity: $showingSessionActivity,
                openSubagentId: $openSubagentId,
                showingUsageDetail: $showingUsageDetail,
                isActivityCollapsed: $isActivityCollapsed,
                hoveredSessionId: $hoveredSessionId
            )
            // The extra grass goes between the header and the panel, which is laid out as in the notch.
            // With the settings open there is no island, and the panel takes that room instead,
            // so the window keeps its size.
            .frame(width: contentWidth, height: contentHeight + (showsGrassIsland ? 0 : extraIslandHeight))
            .padding(.top, showsGrassIsland ? extraIslandHeight : 0)
            .animation(.easeInOut(duration: 0.25), value: showsGrassIsland)
        }
        .padding(.horizontal, Self.horizontalInset)
        .padding(.bottom, Self.bottomInset)
        .background {
            ZStack(alignment: .top) {
                Color.black
                if showsGrassIsland {
                    GrassIslandView(
                        sessions: sessionStore.islandSessions,
                        ceiling: Self.islandCeiling(panelScale: panelScale),
                        selectedSessionId: sessionStore.selectedSessionId,
                        hoveredSessionId: hoveredSessionId
                    )
                    .frame(height: grassHeight, alignment: .bottom)
                }
            }
        }
        .overlay(alignment: .top) {
            if showsGrassIsland {
                GrassTapOverlay(
                    sessions: sessionStore.islandSessions,
                    ceiling: Self.islandCeiling(panelScale: panelScale),
                    hoveredSessionId: $hoveredSessionId,
                    onSelectSession: selectGrassSession
                )
                .frame(height: grassHeight, alignment: .bottom)
            }
        }
        .overlay(alignment: .topLeading) {
            if showsGrassIsland, sessionStore.hiddenIslandSessionCount > 0 {
                IslandHiddenSessionsBadge(count: sessionStore.hiddenIslandSessionCount)
                    .padding(.leading, Self.islandBadgeLeadingInset)
                    .padding(.bottom, Self.islandBadgeBottomInset)
                    .frame(height: grassHeight, alignment: .bottom)
            }
        }
        .overlay(alignment: .topTrailing) {
            if showsGrassIsland {
                activityToggle
            }
        }
        // In the corner across from the one the panel holds on to, so that corner is the one that moves.
        .overlay(alignment: Self.alignment(of: controller.anchor.opposite)) {
            if !controller.isLocked {
                ResizeGrip(corner: controller.anchor.opposite, zoom: controller.zoom) { pressZoom, offset in
                    controller.resize(from: pressZoom, draggedBy: offset)
                }
                .frame(width: ResizeGrip.size, height: ResizeGrip.size)
                .padding(Self.resizeGripInset)
                .accessibilityLabel(String(localized: "Resize"))
            }
        }
        .backgroundPreferenceValue(SessionListAnchorsKey.self) { listAnchors in
            GeometryReader { proxy in
                ClickThroughHoverTracker(
                    controller: controller,
                    targets: hoverTargets(listAnchors: listAnchors, in: proxy),
                    spriteTargets: hoverSpriteTargets(islandWidth: proxy.size.width),
                    hoveredSessionId: $hoveredSessionId
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .coordinateSpace(.named(Self.contentSpace))
        .environment(\.panelScale, panelScale)
        // No notch above this island: the hover name sits over the sprite.
        .environment(\.islandPlacement, .floating)
        // The notch panel's occlusion says nothing about this window: its sprites hold still
        // while the display sleeps or while it steps aside for the open notch.
        .environment(\.isAnimationPaused, animationVisibility.isDisplayAsleep || controller.isSuspended)
        // Number keys pressed in the open notch must not also answer a question in this hidden panel.
        .environment(\.answersQuestionShortcuts, !controller.isSuspended)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { size in
            controller.contentSizeDidChange(size)
        }
        // The zoom is a scale of the finished layout, because nothing else is uniform: the panel scale only
        // stretches the containers, while text, sprites and buttons step between two sizes and paddings stay put.
        .scaleEffect(controller.zoom, anchor: .topLeading)
        // The content is laid out and scaled from the top-left corner, so it stays pinned there
        // instead of drifting to the centre while the window catches up with a new size.
        // No minimum, or a panel zoomed below its natural size would be pushed back out to it.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .animation(.easeInOut(duration: 0.25), value: panelMode)
        .onChange(of: sessionStore.activeSessionCount) { _, count in
            if count < 2 {
                showingSessionActivity = false
            } else if !showingSessionActivity {
                // The session picker took over; don't reopen the subagent when it goes away.
                openSubagentId = nil
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8 * panelScale) {
            // While clicks go through, the lock is the only way back, so nothing takes its place.
            if shouldShowBackButton, !controller.isClickThrough {
                backButton
                    .padding(.leading, 7 * panelScale)
            } else {
                lockButton
                opacityMenu
                PanelHeaderButton(
                    sfSymbol: isMuted ? "bell.slash" : "bell",
                    label: isMuted ? String(localized: "Unmute") : String(localized: "Mute"),
                    action: toggleMute
                )
            }

            Spacer()

            if !showingSettings {
                PanelHeaderButton(
                    sfSymbol: "gearshape",
                    label: String(localized: "Settings"),
                    showsIndicator: updateManager.hasPendingUpdate,
                    action: openSettings
                )
            }
            PanelHeaderButton(
                sfSymbol: "pip.enter",
                label: String(localized: "Return to notch"),
                action: { controller.hide() }
            )
        }
        .padding(.top, NotchContentView.expandedHeaderTopPadding * panelScale)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture(), isEnabled: !controller.isLocked)
    }

    private static func alignment(of corner: FloatingPanelCorner) -> Alignment {
        switch corner {
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
        }
    }

    private var lockButton: some View {
        PanelHeaderButton(
            sfSymbol: controller.isLocked ? "lock.fill" : "lock.open",
            label: controller.isLocked
                ? String(localized: "Unlock position")
                : String(localized: "Lock position"),
            action: toggleLock
        )
        // The one control that still answers while clicks go through, so it is the one that stands out.
        .overlay {
            if controller.isClickThrough {
                Circle().strokeBorder(Color.white, lineWidth: 1.5)
            }
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(Self.contentSpace))
        } action: { frame in
            controller.lockButtonFrameDidChange(frame)
        }
    }

    /// The same places the session list puts its rows. The sprites are looked up apart, because they move.
    private func hoverTargets(listAnchors: SessionListAnchors, in proxy: GeometryProxy) -> FloatingPanelHover.Targets {
        var targets = FloatingPanelHover.Targets()
        targets.rows = listAnchors.rows.map { FloatingPanelHover.Target(sessionId: $0.sessionId, frame: proxy[$0.bounds]) }
        targets.rowsViewport = listAnchors.viewport.map { proxy[$0] } ?? .null
        return targets
    }

    /// Where the island's sprites are at a given moment: the same places, at the same sizes, the island
    /// draws them and their tap targets at. A strolling sprite moves, so this is asked again each time
    /// the cursor does.
    private func hoverSpriteTargets(islandWidth: CGFloat) -> (Date) -> [FloatingPanelHover.Target] {
        guard showsGrassIsland else { return { _ in [] } }
        let islandSize = CGSize(width: islandWidth, height: grassHeight)
        let sessions = sessionStore.islandSessions
        let places = SpriteLayout.places(
            for: sessions,
            islandSize: islandSize,
            ceiling: Self.islandCeiling(panelScale: panelScale),
            panelScale: panelScale,
            reduceMotion: reduceMotion
        )
        let sessionIds = SpriteLayout.depthSorted(sessions).map(\.id)
        return { date in
            FloatingPanelHover.spriteTargets(sessionIds: sessionIds, places: places, islandSize: islandSize, at: date)
        }
    }

    private var opacityMenu: some View {
        let buttonScale: CGFloat = panelScale > 1 ? 17 / 16 : 1
        return Menu {
            ForEach(FloatingPanelController.opacityOptions, id: \.self) { value in
                Toggle(isOn: Binding(
                    get: { abs(controller.opacity - value) < 0.001 },
                    set: { isOn in
                        if isOn { controller.setOpacity(value) }
                    }
                )) {
                    Text(value, format: .percent)
                }
            }
        } label: {
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 16 * buttonScale, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .frame(width: PanelHeaderButton.baseSize * buttonScale, height: PanelHeaderButton.baseSize * buttonScale)
                .background(TerminalColors.subtleBackground)
                .clipShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(String(localized: "Opacity"))
    }

    private var activityToggle: some View {
        Button(action: {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isActivityCollapsed.toggle()
            }
        }) {
            Image(systemName: isActivityCollapsed ? "chevron.down" : "chevron.up")
                .panelFont(size: 12, weight: .medium)
                .foregroundColor(.white.opacity(0.7))
                .padding(8 * panelScale)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isActivityCollapsed ? String(localized: "Show activity") : String(localized: "Hide activity"))
        .offset(y: grassHeight - 30)
        .padding(.trailing, 30)
    }

    private var backButton: some View {
        Button(action: goBack) {
            HStack(spacing: 5 * panelScale) {
                Image(systemName: "chevron.left")
                    .panelFont(size: 11, weight: .semibold)
                Text("Back")
                    .panelFont(size: 12, weight: .medium)
            }
            .foregroundColor(.white.opacity(0.7))
        }
        .buttonStyle(.plain)
    }

    private func toggleLock() {
        haptics.playToggle()
        controller.setLocked(!controller.isLocked)
    }

    private func toggleMute() {
        haptics.playToggle()
        AppSettings.toggleMute()
    }

    private func openSettings() {
        haptics.playNavigationTap()
        settingsPath = []
        showingSettings = true
    }

    private func goBack() {
        if showingSettings {
            switch SettingsScreen.backAction(for: settingsPath) {
            case .popScreen:
                settingsPath.removeLast()
            case .exitSettings:
                showingSettings = false
            }
        } else if showingUsageDetail {
            showingUsageDetail = false
        } else if openSubagentId != nil {
            openSubagentId = nil
        } else if showingSessionActivity {
            showingSessionActivity = false
            sessionStore.clearSelectedSession()
        }
    }

    private func selectGrassSession(_ sessionId: String) {
        showingUsageDetail = false
        openSubagentId = nil
        guard sessionStore.activeSessionCount >= 2 else {
            if let sessionKey = ProviderSessionKey(stableId: sessionId),
               let session = sessionStore.session(for: sessionKey) {
                TerminalJumpService.shared.jump(to: session)
            }
            return
        }

        if sessionStore.selectedSessionId != sessionId || !showingSessionActivity {
            haptics.playSessionSelection()
        }
        if let session = sessionStore.selectSession(matchingStableId: sessionId) {
            TerminalJumpService.shared.jump(to: session)
        }
        showingSessionActivity = true
    }
}

/// Hovers the session under the cursor while the panel lets clicks through. Its window gets no mouse
/// events then, so the sprites' and rows' own hover never fires. It is a view of its own so that only
/// it is redrawn as the cursor moves.
private struct ClickThroughHoverTracker: View {
    let controller: FloatingPanelController
    /// The session rows, which stay put between layouts.
    let targets: FloatingPanelHover.Targets
    /// The island's sprites at a moment. They stroll, so they are placed when the cursor is looked up.
    let spriteTargets: (Date) -> [FloatingPanelHover.Target]
    @Binding var hoveredSessionId: String?

    private var sessionUnderCursor: String? {
        guard let cursor = controller.clickThroughCursor else { return nil }
        var targets = targets
        targets.sprites = spriteTargets(Date())
        return targets.sessionId(at: cursor)
    }

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .onChange(of: sessionUnderCursor) { _, sessionId in
                hoveredSessionId = sessionId
            }
            // Whatever was hovered when the mode changed would otherwise stay lit: its exit never arrives.
            .onChange(of: controller.isClickThrough) { _, _ in
                hoveredSessionId = sessionUnderCursor
            }
    }
}
