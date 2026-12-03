import AppKit
import SwiftUI

/// A scripted tour of Notchi with made-up sessions, for recording a video: a mock Mac screen with Notchi in
/// its notch, the farm it opens into, and the floating window it can pop out to.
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
    static let captionHeight: CGFloat = 92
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

    private static var window: NSWindow?

    static func start() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let model = IslandDemoModel()
        let size = CGSize(width: screenSize.width, height: screenSize.height + captionHeight)
        let hosting = NSHostingView(rootView: IslandDemoView(model: model))
        hosting.frame.size = size

        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        window.isOpaque = true
        window.backgroundColor = .black
        window.level = .floating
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
    let claude = IslandDemoModel.session("demo-0000", name: "landing-page", cwd: "/demo/landing")
    let whiteCat = IslandDemoModel.session("demo-0032", name: "fix-login", cwd: "/demo/app")
    let blackCat = IslandDemoModel.session("demo-0006", name: "release-notes", cwd: "/demo/docs")
    let ghost = IslandDemoModel.session("demo-0049", name: "api-refactor", cwd: "/demo/api")
    let blueClaude = IslandDemoModel.session("demo-0011", name: "data-report", cwd: "/demo/data")

    var stage = Stage.collapsed
    /// What the sprite in the closed notch is doing.
    var notchTask = NotchiTask.idle
    var sessions: [SessionData] = []
    var hovered: String?
    var isLocked = false
    var windowOpacity: Double = 1
    var caption = ""
    var captionDetail = ""

    private static func session(_ id: String, name: String, cwd: String) -> SessionData {
        let session = SessionData(sessionKey: ProviderSessionKey(provider: .claude, rawSessionId: id), cwd: cwd)
        session.updateClaudeSessionName(name)
        return session
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func say(_ caption: String, _ detail: String = "") {
        withAnimation(.easeInOut(duration: 0.3)) {
            self.caption = caption
            self.captionDetail = detail
        }
    }

    private func move(to stage: Stage) {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { self.stage = stage }
    }

    func play() async {
        // Notchi as it ships: a pet in the notch.
        say("Meet Notchi", "It lives in your MacBook's notch and watches your Claude Code sessions")
        await pause(3.2)
        say("It shows what Claude is doing…")
        notchTask = .working
        await pause(2.8)
        say("…and lets you know when it finishes or needs you")
        notchTask = .waiting
        await pause(3)

        // Opening it.
        say("Open it to see every session at once", "Each one is a pet on a little island")
        notchTask = .idle
        move(to: .open)
        await pause(0.8)
        for session in [claude, whiteCat, blackCat, ghost, blueClaude] {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { sessions.append(session) }
            await pause(0.5)
        }
        await pause(1.5)

        // What this fork adds.
        say("Every session gets its own pet", "Half are Claudes in color; the rest a cat, frog, ghost or octopus")
        await pause(3.5)
        say("Meet Peach and Nabito", "The orange-and-white cat and the black cat")
        await pause(3)

        say("Hover to see which session it is")
        for session in [whiteCat, ghost, claude] {
            hovered = session.id
            await pause(1.5)
        }
        hovered = nil
        await pause(0.4)

        say("Idle and working pets wander the grass", "A pet waiting for you stands still")
        claude.updateTask(.working)
        blueClaude.updateTask(.working)
        ghost.updateTask(.waiting)
        await pause(4.5)

        say("They grow as their context fills up", "From 100% to 140% of their size")
        for step in 1...24 {
            claude.updateContextTokens(step * 7_500)
            await pause(0.15)
        }
        await pause(1.5)

        say("Subagents show up as minis", "In their parent's animal and color")
        for (index, type) in ["Explore", "Plan", "Review"].enumerated() {
            whiteCat.startSubagent(id: "demo-sub-\(index)", type: type)
            whiteCat.updateSubagentTask(id: "demo-sub-\(index)", type: type, task: .working)
            await pause(0.8)
        }
        await pause(2.2)

        say("Pick Nabito up and move him", "He does not like that")
        await drag(blackCat, hold: 2.6)
        await pause(1.8)

        // The floating window.
        say("Pop it out into a floating window", "So the farm stays in sight while you work")
        for index in 0..<3 {
            whiteCat.finishSubagent(id: "demo-sub-\(index)")
        }
        ghost.updateTask(.idle)
        move(to: .floating)
        await pause(3.8)

        say("Lock it and make it see-through", "Clicks go to the window behind it")
        withAnimation(.easeInOut(duration: 0.3)) { isLocked = true }
        await pause(0.6)
        withAnimation(.easeInOut(duration: 1.2)) { windowOpacity = 0.55 }
        await pause(3)

        say("Each pet keeps its look, color and spot", "Across restarts and renames")
        withAnimation(.easeInOut(duration: 0.8)) { windowOpacity = 1 }
        await pause(3.5)

        say("Notchi · github.com/sk-ruban/notchi", "Pet farm features proposed in PRs #186–#192")
        await pause(4)
    }

    /// Lifts the session's pet, carries it along a gentle curve toward the front of the island, lets it
    /// struggle and drops it there.
    private func drag(_ session: SessionData, hold: Double) async {
        let spots = SpriteSpotStore.shared
        let island = IslandDemo.islandSize
        let ceiling = IslandDemo.islandCeiling
        let places = SpriteLayout.places(for: sessions, islandSize: island, ceiling: ceiling, panelScale: 1, reduceMotion: false)
        guard let place = places[session.id] else { return }
        let size = SpriteLayout.spriteSize(panelScale: 1, crowdScale: SpriteLayout.crowdScale(count: sessions.count))
        let grass = SpriteLayout.grass(islandSize: island, ceiling: ceiling, spriteSize: size)
        let start = place.position(at: .now)
        // Lifted only as far as it stays below the header, then carried across toward the front.
        let lift = CGPoint(x: start.x, y: max(start.y - 30, ceiling + size - island.height))
        let end = CGPoint(x: start.x > 0 ? start.x - 170 : start.x + 170, y: grass.y.upperBound - 12)
        let distance = CGSize(width: end.x - lift.x, height: end.y - lift.y)
        let steps = 30

        for step in 0...steps / 2 {
            let t = CGFloat(step) / CGFloat(steps / 2)
            spots.hold(session, feet: CGPoint(x: start.x, y: start.y + (lift.y - start.y) * t))
            await pause(1.0 / 30)
        }
        await pause(hold / 2)
        for step in 0...steps {
            let t = CGFloat(step) / CGFloat(steps)
            let eased = t * t * (3 - 2 * t)
            spots.hold(session, feet: CGPoint(
                x: lift.x + distance.width * eased,
                y: lift.y + distance.height * eased - sin(eased * .pi) * 10
            ))
            await pause(1.0 / 30)
        }
        await pause(hold / 2)
        spots.drop(session, feet: end, on: grass)
    }
}

// MARK: - Views

private struct IslandDemoView: View {
    let model: IslandDemoModel

    var body: some View {
        VStack(spacing: 0) {
            DemoScreen(model: model)
                .frame(width: IslandDemo.screenSize.width, height: IslandDemo.screenSize.height)
                .clipped()

            VStack(spacing: 4) {
                Text(model.caption)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(model.captionDetail)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .multilineTextAlignment(.center)
            .frame(width: IslandDemo.screenSize.width, height: IslandDemo.captionHeight)
            .id(model.caption)
            .transition(.opacity)
        }
        .background(Color.black)
        // Its own settings, so the island shows its grass whatever background this Mac's Notchi uses.
        .defaultAppStorage(UserDefaults(suiteName: "notchi-island-demo") ?? .standard)
    }
}

/// A mock Mac screen: wallpaper, a menu bar around the notch, and Notchi.
private struct DemoScreen: View {
    let model: IslandDemoModel

    var body: some View {
        let screen = IslandDemo.screenSize
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.12, blue: 0.32), Color(red: 0.10, green: 0.30, blue: 0.40), Color(red: 0.85, green: 0.50, blue: 0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle().fill(Color(red: 0.95, green: 0.55, blue: 0.40).opacity(0.35)).frame(width: 520).blur(radius: 90).offset(x: 80, y: 260)
            Circle().fill(Color(red: 0.35, green: 0.55, blue: 0.95).opacity(0.30)).frame(width: 460).blur(radius: 90).offset(x: 560, y: -60)

            menuBar
            notchi
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
        }
        .frame(width: screen.width, height: screen.height)
    }

    private var menuBar: some View {
        HStack(spacing: 18) {
            Text("Finder").fontWeight(.bold)
            Text("File")
            Text("Edit")
            Text("View")
            Text("Window")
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

    /// Where Notchi is drawn at each stage, in the screen's own coordinates.
    private var frame: CGRect {
        let screen = IslandDemo.screenSize
        switch model.stage {
        case .collapsed:
            let width = IslandDemo.notchSize.width + IslandDemo.collapsedWing * 2
            return CGRect(x: (screen.width - width) / 2, y: 0, width: width, height: IslandDemo.notchSize.height)
        case .open:
            let size = IslandDemo.panelSize
            return CGRect(x: (screen.width - size.width) / 2, y: 0, width: size.width, height: size.height)
        case .floating:
            let size = IslandDemo.panelSize
            return CGRect(x: screen.width - size.width - 28, y: screen.height - size.height - 28, width: size.width, height: size.height)
        }
    }

    @ViewBuilder
    private var notchi: some View {
        let isFloating = model.stage == .floating
        ZStack(alignment: .top) {
            Group {
                if isFloating {
                    RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.black)
                } else {
                    NotchShape(topCornerRadius: 6, bottomCornerRadius: model.stage == .open ? 26 : 12).fill(Color.black)
                }
            }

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
                .transition(.opacity)

                header(isFloating: isFloating)
                    .transition(.opacity)
            }
        }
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
