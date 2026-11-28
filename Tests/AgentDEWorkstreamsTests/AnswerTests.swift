import AgentDEKit
@testable import AgentDEWorkstreams
import Foundation
import Testing

/// Answers from the panel reach the agent that asked, and only while it runs.
@Suite("Answering asks")
struct AnswerTests {
    func tab(_ session: String?, present: Bool, title: String = "t") -> TabInfo {
        TabInfo(id: UUID(), groupID: UUID(), kind: .agent, folder: "/tmp", groupFolder: "/tmp", title: title,
                agentSession: session, agentPresent: present, state: .none)
    }

    @Test func onlyARunningAgentGetsTheAnswer() {
        let running = tab("s-1", present: true)
        #expect(WorkstreamsModel.askRecipient(session: "s-1", tabs: [running]) == .tab(running.id))
        // Quit back to its shell: the tab still has the session, but typing would run the reply there.
        let quit = tab("s-1", present: false, title: "fix login")
        #expect(WorkstreamsModel.askRecipient(session: "s-1", tabs: [quit]) == .notRunning("fix login"))
        #expect(WorkstreamsModel.askRecipient(session: "s-2", tabs: [running]) == .notOpen)
        #expect(WorkstreamsModel.askRecipient(session: nil, tabs: []) == .viewing)
    }
}

/// Each tab's agent is recorded as its own kind, so other agents see what they're messaging.
@Suite("Agent kinds")
struct AgentKindTests {
    func tab(_ kind: TabKind, _ agent: String?) -> TabInfo {
        TabInfo(id: UUID(), groupID: UUID(), kind: kind, agentID: agent, folder: "/tmp", groupFolder: "/tmp", title: "t",
                agentSession: "s", agentPresent: true, state: .none)
    }

    @Test func tabsRecordTheirAgentsKind() {
        #expect(WorkstreamsModel.kind(of: tab(.agent, "codex")) == "codex")
        #expect(WorkstreamsModel.kind(of: tab(.agent, "antigravity")) == "antigravity")
        #expect(WorkstreamsModel.kind(of: tab(.agent, "claude")) == "claude")
        #expect(WorkstreamsModel.kind(of: tab(.shell, nil)) == "claude")   // Claude started in a shell tab
    }
}
