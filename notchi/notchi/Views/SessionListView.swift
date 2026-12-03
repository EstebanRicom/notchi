import SwiftUI

/// Where the session rows and the visible part of their list are, for a panel that has to work out
/// hover itself because its window gets no mouse events.
struct SessionListAnchors {
    var rows: [(sessionId: String, bounds: Anchor<CGRect>)] = []
    var viewport: Anchor<CGRect>?
}

struct SessionListAnchorsKey: PreferenceKey {
    static let defaultValue = SessionListAnchors()

    static func reduce(value: inout SessionListAnchors, nextValue: () -> SessionListAnchors) {
        let next = nextValue()
        value.rows += next.rows
        value.viewport = next.viewport ?? value.viewport
    }
}

struct SessionListView: View {
    let sessions: [SessionData]
    let titleForSession: (SessionData) -> String
    let selectedSessionId: String?
    @Binding var hoveredSessionId: String?
    let onSelectSession: (String) -> Void
    let onSelectSubagent: (_ sessionId: String, _ subagentId: String) -> Void
    let onDeleteSession: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Sessions")
                .panelFont(size: 11, weight: .medium)
                .foregroundColor(TerminalColors.secondaryText)
                .padding(.top, 8)
                .padding(.bottom, 8)

            ScrollView {
                VStack(spacing: 2) {
                    ForEach(sessions) { session in
                        SessionRowView(
                            session: session,
                            title: titleForSession(session),
                            isSelected: session.id == selectedSessionId,
                            isHovered: session.id == hoveredSessionId,
                            onTap: { onSelectSession(session.id) },
                            onHover: { updateHover($0, sessionId: session.id) },
                            onDelete: { onDeleteSession(session.id) }
                        )
                        .anchorPreference(key: SessionListAnchorsKey.self, value: .bounds) { bounds in
                            SessionListAnchors(rows: [(session.id, bounds)])
                        }

                        ForEach(session.activeSubagents) { subagent in
                            SubagentRowView(
                                subagent: subagent,
                                accentColor: SessionAppearance(session: session).color.color,
                                onTap: { onSelectSubagent(session.id, subagent.id) },
                                onHover: { updateHover($0, sessionId: session.id) }
                            )
                        }
                    }
                }
            }
            .frame(maxHeight: 200)
            .transformAnchorPreference(key: SessionListAnchorsKey.self, value: .bounds) { anchors, bounds in
                anchors.viewport = bounds
            }
        }
    }

    private func updateHover(_ hovering: Bool, sessionId: String) {
        if hovering {
            hoveredSessionId = sessionId
        } else if hoveredSessionId == sessionId {
            // SwiftUI may deliver a leave after another row's enter; only the owner clears.
            hoveredSessionId = nil
        }
    }
}
