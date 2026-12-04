import AppKit
import SwiftUI

/// A scripted tour of Notchi Pet Farm with made-up sessions, for recording a video: a mock Mac screen
/// with the farm open under the notch, a pointer that hovers and drags, the floating window, and the notch.
///
/// Launched with `NOTCHI_DEMO=1`, the app opens only this window: no notch panel, no hooks, no socket, so
/// it never touches the sessions of a Notchi that is already running. It prints `DEMO_RECT x y w h` (screen
/// points from the top-left of the main display) for `screencapture -R`, plays the script, prints
/// `DEMO_DONE` and stays on its last frame until whoever records it closes it.
@MainActor
enum IslandDemo {
    static var isRequested: Bool {
        ProcessInfo.processInfo.environment["NOTCHI_DEMO"] == "1"
    }

    /// The mock screen.
    static let screenSize = CGSize(width: 1000, height: 620)
    static let menuBarHeight: CGFloat = 32
    static let captionHeight: CGFloat = 110
    /// The island inside the open panel, the same in the notch and the floating window.
    static let islandSize = CGSize(width: 520, height: 236)
    /// How far the header (the notch's own row, or the floating window's buttons) hangs over the island.
    static let islandCeiling: CGFloat = 34
    static let panelInset: CGFloat = 12
    static var panelSize: CGSize {
        CGSize(width: islandSize.width + panelInset * 2, height: islandSize.height + panelInset + 4)
    }
    static let notchSize = CGSize(width: 190, height: menuBarHeight)
    static let collapsedWing: CGFloat = 46

    /// Where Notchi is drawn at each stage, in the mock screen's coordinates.
    static func panelFrame(for stage: IslandDemoModel.Stage) -> CGRect {
        switch stage {
        case .collapsed:
            let width = notchSize.width + collapsedWing * 2
            return CGRect(x: (screenSize.width - width) / 2, y: 0, width: width, height: notchSize.height)
        case .open:
            return CGRect(x: (screenSize.width - panelSize.width) / 2, y: 0, width: panelSize.width, height: panelSize.height)
        case .floating:
            return CGRect(
                x: screenSize.width - panelSize.width - 28,
                y: screenSize.height - panelSize.height - 28,
                width: panelSize.width,
                height: panelSize.height
            )
        }
    }

    /// The island's rectangle inside the panel, in the mock screen's coordinates.
    static func islandFrame(for stage: IslandDemoModel.Stage) -> CGRect {
        let panel = panelFrame(for: stage)
        return CGRect(x: panel.minX + panelInset, y: panel.minY + 4, width: islandSize.width, height: islandSize.height)
    }

    private static var window: NSWindow?

    static func start() {
        NSApplication.shared.setActivationPolicy(.accessory)
        // A minute of video has to show what an hour of real use does.
        GrassSpriteStroll.demoPace = .init(
            reach: CGSize(width: 70, height: 18),
            slotDurations: 5...6,
            slotMargin: 0.3,
            slotsPerPatch: 2,
            walkSpeeds: 20...28
        )
        // Its own stores, so the made-up sessions' looks, picks and spots never reach this Mac's settings.
        let defaults = UserDefaults(suiteName: "notchi-island-demo") ?? .standard
        defaults.removePersistentDomain(forName: "notchi-island-demo")
        SessionLookStore.shared = SessionLookStore(defaults: defaults)
        SessionColorStore.shared = SessionColorStore(defaults: defaults)
        SessionPetStore.shared = SessionPetStore(defaults: defaults)
        SpriteSpotStore.shared = SpriteSpotStore(defaults: defaults)
        let model = IslandDemoModel()
        let size = CGSize(width: screenSize.width, height: screenSize.height + captionHeight)
        let hosting = NSHostingView(rootView: IslandDemoView(model: model))
        hosting.frame.size = size

        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        window.isOpaque = true
        window.backgroundColor = .black
        // Above everything and on every Space, so a recording of its rectangle can only ever show it.
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.hasShadow = false
        let screen = NSScreen.main?.frame ?? .zero
        window.setFrameOrigin(CGPoint(x: 60, y: screen.height - 60 - size.height))
        window.orderFrontRegardless()
        self.window = window

        let rect = window.frame
        print("DEMO_RECT \(Int(rect.minX)) \(Int(screen.height - rect.maxY)) \(Int(rect.width)) \(Int(rect.height))")
        fflush(stdout)

        // It stays open on its last frame; whoever records it closes it, so a recording that runs a
        // little long never catches what is behind the window.
        Task { @MainActor in
            // A moment for the recorder to attach before anything moves.
            try? await Task.sleep(for: .seconds(2))
            await model.play()
            print("DEMO_DONE")
            fflush(stdout)
        }
    }
}

@MainActor
@Observable
final class IslandDemoModel {
    enum Stage {
        case collapsed, open, floating
    }

    // Ids whose random looks (see `SessionAppearance`) give the cast below.
    let claude = IslandDemoModel.session("demo-0000", name: "landing-page")
    let peach = IslandDemoModel.session("demo-0032", name: "Peach")
    let nabito = IslandDemoModel.session("demo-0006", name: "Nabito")
    let ghost = IslandDemoModel.session("demo-0049", name: "api-refactor")
    let frog = IslandDemoModel.session("demo-0016", name: "fix-login")
    let octopus = IslandDemoModel.session("demo-0004", name: "data-report")
    /// Starts mid-video, to show a new conversation bringing a new pet.
    let newcomer = IslandDemoModel.session("demo-0011", name: "onboarding")

    var stage = Stage.open
    var islandVisible = true
    /// What the sprite in the closed notch is doing.
    var notchTask = NotchiTask.waiting
    var sessions: [SessionData] = []
    var hovered: String?
    var isLocked = false
    var windowOpacity: Double = 1
    var zoom: CGFloat = 1.75
    var zoomAnchor = UnitPoint.top
    /// The pointer, in the mock screen's coordinates; nil hides it.
    var cursor: CGPoint?
    var isGrabbing = false
    var caption = ""
    var captionDetail = ""
    var captionOpacity: Double = 0
    /// While set, the terminal shows a fresh Claude Code start: this much of `claude` typed so far.
    var newConversationTyped: String?
    var newConversationStarted = false
    /// Rings the notch and points at it.
    var notchHighlight = false

    private static func session(_ id: String, name: String) -> SessionData {
        let session = SessionData(sessionKey: ProviderSessionKey(provider: .claude, rawSessionId: id), cwd: "/demo/\(name)")
        session.updateClaudeSessionName(name)
        return session
    }

    private var cast: [SessionData] { [claude, peach, nabito, ghost, frog, octopus] }
    private var everyone: [SessionData] { cast + [newcomer] }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Fades the old caption out before the new one fades in, so two never overlap.
    private func say(_ caption: String, _ detail: String = "") async {
        if captionOpacity > 0 {
            withAnimation(.easeIn(duration: 0.18)) { captionOpacity = 0 }
            await pause(0.2)
        }
        self.caption = caption
        self.captionDetail = detail
        withAnimation(.easeOut(duration: 0.25)) { captionOpacity = caption.isEmpty ? 0 : 1 }
    }

    private func camera(_ zoom: CGFloat, _ anchor: UnitPoint, duration: Double = 0.7) {
        withAnimation(.easeInOut(duration: duration)) {
            self.zoom = zoom
            self.zoomAnchor = anchor
        }
    }

    private func moveCursor(to point: CGPoint, duration: Double = 0.45) async {
        if cursor == nil {
            cursor = CGPoint(x: point.x + 140, y: point.y + 90)
            await pause(0.05)
        }
        withAnimation(.easeInOut(duration: duration)) { cursor = point }
        await pause(duration)
    }

    // MARK: Where things are

    private var size: CGFloat {
        SpriteLayout.spriteSize(panelScale: 1, crowdScale: SpriteLayout.crowdScale(count: everyone.count))
    }

    private var grass: GrassSpriteStroll.Area {
        SpriteLayout.grass(islandSize: IslandDemo.islandSize, ceiling: IslandDemo.islandCeiling, spriteSize: size)
    }

    /// Where a session's pet's feet are now, as an offset from the island's bottom middle.
    private func feet(of session: SessionData) -> CGPoint? {
        SpriteLayout.places(
            for: sessions,
            islandSize: IslandDemo.islandSize,
            ceiling: IslandDemo.islandCeiling,
            panelScale: 1,
            reduceMotion: false
        )[session.id]?.position(at: .now)
    }

    /// A point given as an offset from the island's bottom middle, on the mock screen.
    private func onScreen(_ feet: CGPoint, raisedBy rise: CGFloat = 0) -> CGPoint {
        let island = IslandDemo.islandFrame(for: stage)
        return CGPoint(x: island.midX + feet.x, y: island.maxY + feet.y - rise)
    }

    /// Spreads the cast over the grass, each at a spot of its own, the way someone might have arranged them.
    private func arrange() {
        let spots: [(SessionData, CGFloat, CGFloat)] = [
            (frog, 0.06, 0.75), (claude, 0.28, 0.12), (peach, 0.44, 0.78),
            (ghost, 0.63, 0.30), (nabito, 0.80, 0.92), (octopus, 0.97, 0.15),
            (newcomer, 0.83, 0.52),
        ]
        for (session, x, depth) in spots {
            let spot = SpriteSpotStore.Spot(x: x, depth: depth, droppedAt: .now)
            SpriteSpotStore.shared.drop(session, feet: SpriteSpotStore.feet(for: spot, on: grass), on: grass)
        }
    }

    // MARK: The script

    func play() async {
        arrange()
        // Everyone stands still until the wandering scene, then sets off together.
        for session in everyone {
            session.restartStroll(at: .distantFuture)
        }
        ghost.updateTask(.waiting)
        await pause(0.3)

        // Cold open on the farm, pets popping in.
        await say("One pet per Claude Code session", "Cats, frogs, ghosts, octopuses and Claudes in color")
        for session in cast {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { sessions.append(session) }
            await pause(0.3)
        }
        claude.updateTask(.working)
        frog.updateTask(.working)
        await pause(1.8)

        // Peach, Nabito, and names on hover.
        await say("Meet Peach and Nabito", "Hover a pet to see its session")
        for session in [peach, nabito, claude] {
            guard let feet = feet(of: session) else { continue }
            await moveCursor(to: onScreen(feet, raisedBy: size * 0.45))
            hovered = session.id
            await pause(1.25)
        }
        hovered = nil
        withAnimation(.easeOut(duration: 0.3)) { cursor = nil }

        // A new conversation brings a new pet.
        await say("Every new conversation adds a pet", "Start Claude Code and one more moves in")
        camera(1.3, .top)
        newConversationTyped = ""
        await pause(0.8)
        for letter in "claude" {
            newConversationTyped?.append(letter)
            await pause(0.11)
        }
        await pause(0.35)
        newConversationStarted = true
        await pause(0.4)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { sessions.append(newcomer) }
        await pause(1.8)
        camera(1.75, .top)
        await pause(0.7)

        // Wandering.
        await say("They wander while Claude works", "The one standing still with a ! needs you")
        for session in everyone where session !== ghost {
            session.restartStroll(at: .now)
        }
        await pause(5)

        // Growing with context.
        await say("The fuller the context, the bigger the pet", "Context 0%")
        for step in 1...20 {
            claude.updateContextTokens(step * 9_000)
            captionDetail = "Context \(step * 9_000 * 100 / 200_000)%"
            await pause(0.12)
        }
        await pause(1.2)

        // Subagents.
        await say("Subagents tag along as minis", "In their parent's animal and color")
        for (index, type) in ["Explore", "Plan", "Review"].enumerated() {
            peach.startSubagent(id: "demo-sub-\(index)", type: type)
            peach.updateSubagentTask(id: "demo-sub-\(index)", type: type, task: .working)
            await pause(0.5)
        }
        await pause(1.8)
        for index in 0..<3 {
            peach.finishSubagent(id: "demo-sub-\(index)")
        }

        // Picking one up.
        await say("Pick one up. Nabito hates it.")
        await drag(nabito, to: (x: 0.56, depth: 0.04), hold: 2.4)
        await pause(1.2)

        // The floating window, over the terminal's finished task.
        newConversationTyped = nil
        newConversationStarted = false
        camera(1, .top)
        await pause(0.6)
        await say("Pop the farm out of the notch", "So it stays in sight while you work")
        let pip = IslandDemo.panelFrame(for: .open)
        await moveCursor(to: CGPoint(x: pip.maxX - 26, y: pip.minY + 17))
        await pause(0.25)
        withAnimation(.spring(response: 0.7, dampingFraction: 0.86)) { stage = .floating }
        withAnimation(.easeOut(duration: 0.3)) { cursor = nil }
        await pause(1.6)

        await say("Lock it, fade it, click right through")
        camera(1.6, .bottomTrailing, duration: 0.8)
        await pause(0.8)
        let window = IslandDemo.panelFrame(for: .floating)
        await moveCursor(to: CGPoint(x: window.minX + 29, y: window.minY + 17))
        withAnimation(.easeInOut(duration: 0.2)) { isLocked = true }
        await pause(0.4)
        withAnimation(.easeInOut(duration: 1.0)) { windowOpacity = 0.45 }
        await moveCursor(to: CGPoint(x: window.midX - 60, y: window.midY + 20), duration: 0.8)
        await pause(1.2)
        withAnimation(.easeOut(duration: 0.3)) { cursor = nil }

        // Back in the notch.
        await say("It all lives in your MacBook's notch", "Click the notch to open the farm")
        withAnimation(.easeInOut(duration: 0.25)) { islandVisible = false }
        camera(1, .top)
        await pause(0.25)
        withAnimation(.spring(response: 0.6, dampingFraction: 0.9)) {
            stage = .collapsed
            windowOpacity = 1
        }
        await pause(0.6)
        camera(2.2, .top, duration: 0.8)
        await pause(0.6)
        withAnimation(.easeOut(duration: 0.4)) { notchHighlight = true }
        await pause(3.2)
        withAnimation(.easeIn(duration: 0.3)) { notchHighlight = false }

        // End card.
        camera(1, .top, duration: 0.6)
        await say("Notchi Pet Farm · github.com/EstebanRicom/notchi", "A fork of Notchi by sk-ruban · free and open source")
        await pause(3)
    }

    /// Carries the session's pet by the scruff with a closed hand, lets it struggle and drops it at a
    /// share of the grass.
    private func drag(_ session: SessionData, to target: (x: CGFloat, depth: CGFloat), hold: Double) async {
        let spots = SpriteSpotStore.shared
        let island = IslandDemo.islandSize
        guard let start = feet(of: session) else { return }
        let end = SpriteSpotStore.feet(for: .init(x: target.x, depth: target.depth, droppedAt: .now), on: grass)
        let lift = CGPoint(x: start.x, y: max(start.y - 55, IslandDemo.islandCeiling + size - island.height))
        let distance = CGSize(width: end.x - lift.x, height: end.y - lift.y)
        // The hand holds the top of the head.
        func hand(_ feet: CGPoint) -> CGPoint { onScreen(feet, raisedBy: size * 0.95) }

        await moveCursor(to: hand(start))
        isGrabbing = true
        let steps = 30
        for step in 0...steps / 2 {
            let t = CGFloat(step) / CGFloat(steps / 2)
            let feet = CGPoint(x: start.x, y: start.y + (lift.y - start.y) * t)
            spots.hold(session, feet: feet)
            cursor = hand(feet)
            await pause(1.0 / 30)
        }
        await pause(hold / 2)
        for step in 0...steps {
            let t = CGFloat(step) / CGFloat(steps)
            let eased = t * t * (3 - 2 * t)
            let feet = CGPoint(
                x: lift.x + distance.width * eased,
                y: lift.y + distance.height * eased - sin(eased * .pi) * 14
            )
            spots.hold(session, feet: feet)
            cursor = hand(feet)
            await pause(1.0 / 30)
        }
        await pause(hold / 2)
        spots.drop(session, feet: end, on: grass)
        isGrabbing = false
        await pause(0.3)
        withAnimation(.easeOut(duration: 0.3)) { cursor = nil }
    }
}

// MARK: - Views

private struct IslandDemoView: View {
    let model: IslandDemoModel

    var body: some View {
        VStack(spacing: 0) {
            DemoScreen(model: model)
                .scaleEffect(model.zoom, anchor: model.zoomAnchor)
                .frame(width: IslandDemo.screenSize.width, height: IslandDemo.screenSize.height)
                .clipped()

            VStack(spacing: 6) {
                Text(model.caption)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(model.captionDetail)
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.68))
                    .monospacedDigit()
            }
            .multilineTextAlignment(.center)
            .opacity(model.captionOpacity)
            .frame(width: IslandDemo.screenSize.width, height: IslandDemo.captionHeight)
        }
        .background(Color.black)
        // Its own settings, so the island shows its grass whatever background this Mac's Notchi uses.
        .defaultAppStorage(UserDefaults(suiteName: "notchi-island-demo") ?? .standard)
    }
}

/// A mock Mac screen: wallpaper, a terminal, a menu bar around the notch, Notchi and a pointer.
private struct DemoScreen: View {
    let model: IslandDemoModel

    var body: some View {
        let screen = IslandDemo.screenSize
        let frame = IslandDemo.panelFrame(for: model.stage)
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.12, blue: 0.32), Color(red: 0.10, green: 0.30, blue: 0.40), Color(red: 0.85, green: 0.50, blue: 0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            terminal
                .frame(width: 600, height: 300)
                .position(x: 640, y: 440)

            menuBar
            // The notch itself, which Notchi wraps around.
            NotchShape(topCornerRadius: 6, bottomCornerRadius: 12)
                .fill(Color.black)
                .frame(width: IslandDemo.notchSize.width, height: IslandDemo.notchSize.height)
                .position(x: screen.width / 2, y: IslandDemo.notchSize.height / 2)

            notchi
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)

            if model.notchHighlight {
                notchCallout
                    .transition(.opacity)
            }

            if let cursor = model.cursor {
                pointer
                    .position(x: cursor.x + 9, y: cursor.y + 12)
                    .transition(.opacity)
            }
        }
        .frame(width: screen.width, height: screen.height)
    }

    private var menuBar: some View {
        HStack(spacing: 18) {
            Text("Finder").fontWeight(.bold)
            Text("File")
            Text("Edit")
            Text("View")
            Spacer()
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("9:41")
        }
        .font(.system(size: 13))
        .foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 18)
        .frame(width: IslandDemo.screenSize.width, height: IslandDemo.menuBarHeight)
        .background(Color.black.opacity(0.18))
    }

    /// A terminal running Claude Code, for the see-through floating window to show.
    private var terminal: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Circle().fill(Color(red: 1, green: 0.37, blue: 0.34)).frame(width: 11)
                Circle().fill(Color(red: 1, green: 0.74, blue: 0.18)).frame(width: 11)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 11)
            }
            .padding(12)
            if let typed = model.newConversationTyped {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 0) {
                        Text("~/projects/onboarding $ ").foregroundStyle(Color(red: 0.45, green: 0.8, blue: 0.5))
                        Text(typed).foregroundStyle(.white)
                        if !model.newConversationStarted {
                            Rectangle().fill(.white.opacity(0.8)).frame(width: 8, height: 15)
                        }
                    }
                    if model.newConversationStarted {
                        Text("✻ Welcome to Claude Code!").foregroundStyle(Color(red: 0.85, green: 0.47, blue: 0.34))
                        Text("  cwd: ~/projects/onboarding").foregroundStyle(.white.opacity(0.55))
                        Text("> ").foregroundStyle(.white)
                    }
                }
                .font(.system(size: 15, design: .monospaced))
                .padding(.horizontal, 16)
            } else {
            VStack(alignment: .leading, spacing: 7) {
                Text("> refactor the pricing page and add tests").foregroundStyle(.white)
                Text("✻ Reading src/pricing/PricingTable.tsx").foregroundStyle(Color(red: 0.85, green: 0.47, blue: 0.34))
                Text("  ⎿  Read 182 lines").foregroundStyle(.white.opacity(0.55))
                Text("✻ Editing src/pricing/PricingTable.tsx").foregroundStyle(Color(red: 0.85, green: 0.47, blue: 0.34))
                Text("  ⎿  +24 −9").foregroundStyle(Color(red: 0.45, green: 0.8, blue: 0.5))
                Text("✻ Running npm test -- pricing").foregroundStyle(Color(red: 0.85, green: 0.47, blue: 0.34))
                Text("  ⎿  14 passed").foregroundStyle(Color(red: 0.45, green: 0.8, blue: 0.5))
                Text("● Done. The table now reads its tiers from the config.").foregroundStyle(.white)
            }
            .font(.system(size: 13, design: .monospaced))
            .padding(.horizontal, 16)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.11, green: 0.11, blue: 0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }

    /// A glowing ring around Notchi in the notch, and an arrow naming it.
    private var notchCallout: some View {
        let notch = IslandDemo.panelFrame(for: .collapsed)
        return ZStack(alignment: .topLeading) {
            UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
                .stroke(Color(red: 1, green: 0.78, blue: 0.4), lineWidth: 2.5)
                .shadow(color: Color(red: 1, green: 0.7, blue: 0.3).opacity(0.9), radius: 8)
                .frame(width: notch.width + 10, height: notch.height + 6)
                .position(x: notch.midX, y: (notch.height + 6) / 2 - 1)
            VStack(spacing: 2) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 22, weight: .heavy))
                Text("the notch")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
            }
            .foregroundStyle(Color(red: 1, green: 0.82, blue: 0.5))
            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
            .position(x: notch.midX, y: notch.maxY + 40)
        }
        .frame(width: IslandDemo.screenSize.width, height: IslandDemo.screenSize.height, alignment: .topLeading)
    }

    private var pointer: some View {
        let symbol = model.isGrabbing ? "hand.raised.fill" : "cursorarrow"
        return ZStack {
            Image(systemName: symbol).font(.system(size: 24, weight: .black)).foregroundStyle(.black)
            Image(systemName: symbol).font(.system(size: 20, weight: .regular)).foregroundStyle(.white)
        }
        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
    }

    private var shape: UnevenRoundedRectangle {
        switch model.stage {
        case .collapsed:
            UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12, style: .continuous)
        case .open:
            UnevenRoundedRectangle(bottomLeadingRadius: 26, bottomTrailingRadius: 26, style: .continuous)
        case .floating:
            UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous)
        }
    }

    private var notchi: some View {
        let isFloating = model.stage == .floating
        return ZStack(alignment: .top) {
            shape.fill(Color.black)

            if model.stage == .collapsed {
                collapsed
                    .transition(.opacity)
            } else {
                GrassIslandView(
                    sessions: model.sessions,
                    ceiling: IslandDemo.islandCeiling,
                    hoveredSessionId: model.hovered
                )
                .frame(width: IslandDemo.islandSize.width, height: IslandDemo.islandSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, 4)
                .environment(\.islandPlacement, isFloating ? .floating : .notch)
                .opacity(model.islandVisible ? 1 : 0)

                header(isFloating: isFloating)
                    .opacity(model.islandVisible ? 1 : 0)
            }
        }
        // Nothing reaches past the panel while it changes shape.
        .clipShape(shape)
        .opacity(model.windowOpacity)
        .shadow(color: .black.opacity(isFloating ? 0.45 : 0), radius: 18, y: 8)
    }

    private var collapsed: some View {
        let state = NotchiState(task: model.notchTask, spriteFamily: .claude)
        return HStack(spacing: 0) {
            SpriteSheetView(
                spriteSheet: state.spriteSheetName,
                frameCount: state.frameCount,
                columns: state.columns,
                fps: state.animationFPS
            )
            .frame(width: 26, height: 26)
            .frame(width: IslandDemo.collapsedWing)
            Spacer()
            Circle()
                .trim(from: 0, to: 0.62)
                .stroke(Color(red: 0.85, green: 0.47, blue: 0.34), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .background(Circle().stroke(Color.white.opacity(0.15), lineWidth: 3))
                .frame(width: 14, height: 14)
                .frame(width: IslandDemo.collapsedWing)
        }
        .frame(height: IslandDemo.notchSize.height)
    }

    /// The header row over the island: in the notch it runs either side of the notch itself.
    private func header(isFloating: Bool) -> some View {
        HStack(spacing: 14) {
            if isFloating {
                Image(systemName: model.isLocked ? "lock.fill" : "lock.open")
            }
            Spacer()
            Image(systemName: "gearshape.fill")
            Image(systemName: isFloating ? "pip.enter" : "pip.exit")
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white.opacity(0.75))
        .padding(.horizontal, 22)
        .frame(height: IslandDemo.islandCeiling)
    }
}
