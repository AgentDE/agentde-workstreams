import Foundation
import SwiftUI
import AgentDEKit
import Testing
import WorkstreamKit
@testable import AgentDEWorkstreams

@Suite("Workstream panel")
struct PanelTests {
    @Test func shortTimes() {
        let now = Date()
        #expect(PanelSectionTime.short(now.addingTimeInterval(-20), now: now) == "now")
        #expect(PanelSectionTime.short(now.addingTimeInterval(-180), now: now) == "3m")
        #expect(PanelSectionTime.short(now.addingTimeInterval(-7_300), now: now) == "2h")
        #expect(PanelSectionTime.short(now.addingTimeInterval(-4 * 86_400), now: now) == "4d")
    }
}

@Suite("Answer buttons")
@MainActor
struct AnswerButtonWrapTests {
    /// A button wider than the card on its own wraps its text inside the card instead of running off the edge.
    @Test func aLongAnswerWrapsWithinTheRow() {
        let long = "Ship without telemetry; judge from warehouse plays and completion instead"
        func height(_ text: String) -> CGFloat {
            let renderer = ImageRenderer(content: FlowRow { Text(text).font(.system(size: 12)) })
            renderer.proposedSize = ProposedViewSize(width: 200, height: nil)
            return renderer.nsImage?.size.height ?? 0
        }
        let oneLine = height("Short")
        #expect(oneLine > 0)
        #expect(height(long) > 2 * oneLine)
    }
}

@Suite("Agents and their tabs")
struct AgentTabTests {
    /// An agent whose tab never learned its session (Codex before its hook reports) is found by the tab its entry
    /// names, so its messages are delivered and it's shown by the tab's title, not "tab-…".
    @Test func aStandInFindsItsTabByTheEntry() {
        let id = UUID()
        let tab = TabInfo(id: id, groupID: UUID(), kind: .agent, agentID: "codex", folder: "/w", groupFolder: "/w", title: "devenv_codex",
                          agentSession: nil, agentPresent: true, state: .none)
        let standIn = Workstream.Agent(session: AgentContext.placeholderSession(tab: id.uuidString), kind: "codex", tab: id.uuidString)
        #expect(WorkstreamsModel.tab(of: standIn, in: [tab])?.title == "devenv_codex")
        #expect(WorkstreamsModel.tab(of: Workstream.Agent(session: "gone", kind: "codex", tab: UUID().uuidString), in: [tab]) == nil)
        // Once the tab runs a session of its own (a /clear, another agent), an older entry naming it doesn't match.
        let busy = TabInfo(id: id, groupID: UUID(), kind: .agent, agentID: "codex", folder: "/w", groupFolder: "/w", title: "devenv_codex",
                           agentSession: "real-session", agentPresent: true, state: .none)
        #expect(WorkstreamsModel.tab(of: standIn, in: [busy]) == nil)
    }
}

@Suite("Workstreams' side-panel tabs")
struct WorkstreamsPanelTabTests {
    /// Every agent tab gets Workstream and Activity, in a workstream or not; other tabs get neither.
    @Test func activityShowsForAnAgentTabWithoutAWorkstream() {
        let agent = TabInfo(id: UUID(), groupID: UUID(), kind: .agent, agentID: "codex", folder: "/w", groupFolder: "/w", title: "t",
                            agentSession: nil, agentPresent: true, state: .none)
        #expect(WorkstreamsExtension.panelTabs(for: agent).map(\.id) == ["workstream", "activity"])
        let shell = TabInfo(id: UUID(), groupID: UUID(), kind: .shell, folder: "/w", groupFolder: "/w", title: "s",
                            agentSession: nil, agentPresent: false, state: .none)
        #expect(WorkstreamsExtension.panelTabs(for: shell).isEmpty)
    }
}
