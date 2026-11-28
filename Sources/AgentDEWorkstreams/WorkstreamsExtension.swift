import AgentDEKit
import AgentDEWidgets
import SwiftUI
import WorkstreamKit

/// Workstreams as a native extension: the panel beside each agent's chat, the `workstream` MCP server's
/// environment for each tab, and the Usage widget's numbers. See docs/WORKSTREAMS.md.
public final class WorkstreamsExtension: AgentDEExtension, WidgetProvider {
    public let id = "workstreams"
    public let name = "Workstreams"
    public private(set) var host: AgentDEHost?
    public private(set) lazy var model = WorkstreamsModel(ext: self)

    public init() {}

    public func start(host: AgentDEHost) {
        self.host = host
        // Links other extensions open in the viewer count as artifacts in the panel too.
        ArtifactLinks.rules = host.extensions.flatMap(\.linkRules).map {
            ArtifactLinks.Rule(pattern: $0.pattern, marker: $0.marker, canonical: $0.canonical, openURL: $0.openURL, title: $0.title)
        }
        model.startWorkstreams()
    }

    public func stop() {
        model.saveTranscriptSnapshots()
        model.flushWrites(timeout: 3)
    }

    public func settingsView() -> AnyView? {
        AnyView(Form { ConnectAgentsSetting(model: model); MemoryLimitSetting(store: model.workstreamStore) }.formStyle(.grouped))
    }

    /// Claude's 5-hour and 7-day limits used, from the status line.
    public func statusBarItem() -> AnyView? { AnyView(RateLimitsItem(model: model)) }

    /// Usage: how long agents worked, and roughly what it cost, per workstream.
    public var widgets: [WidgetDefinition] {
        [WidgetDefinition(id: "usage", name: "Usage") { [model] in AnyView(UsageWidget().environment(model)) }]
    }

    public func launchEnvironment(for tab: TabInfo) -> [String: String] {
        guard host != nil else { return [:] }
        var env = [WorkstreamEnvironment.tabID: tab.id.uuidString]
        // The workstream this terminal's agent sessions attach to, when the tab has one, for the `workstream` MCP server.
        if let id = model.workstreamID(of: tab) { env[WorkstreamEnvironment.workstreamID] = id }
        let dir = model.workstreamStore.directory.path
        if dir != WorkstreamStore.defaultDirectory.path { env["WORKSTREAM_DIR"] = dir }
        return env
    }

    public func agentSessionsChanged() { model.attachAgentSessions() }
    public func liveSessionsChanged(_ live: Set<String>) { model.updateLiveSessions(live) }
    public func agentWentIdle(_ tab: TabInfo) {
        model.takeDueDefaults()
        model.clearLapsedStatus(after: tab)
    }

    public func tabClosing(_ tab: TabInfo) { model.detachAgent(of: tab) }

    /// A background session already in a workstream rejoins it. A fork (`/fork`) gets a workstream of its own,
    /// starting with a copy of its parent's overview, rules and memory; any other gets a new, empty one.
    public func backgroundSessionOpened(_ tab: TabInfo, session: String?, forkParent: String?) {
        if let session, let id = model.workstreamSessionIndex[session], forkParent == nil || id != model.workstreamSessionIndex[forkParent!] {
            model.setWorkstreamID(id, of: tab.id)
        } else if let forkParent, let id = model.workstreamSessionIndex[forkParent] {
            model.forkWorkstream(from: id, for: tab.id)
        }
    }

    /// Right-click → Fork Session: the same as `/fork`.
    public func tabForked(_ tab: TabInfo, from parent: TabInfo) {
        guard let id = model.workstreamID(of: parent) else { return }
        model.forkWorkstream(from: id, for: tab.id, name: tab.title)
    }

    public func wantsAttention(_ tab: TabInfo) -> Bool { host != nil && !model.openAsks(for: tab).isEmpty }

    public func declaredStatus(_ tab: TabInfo) -> DeclaredStatus? { host != nil ? model.declaredStatus(for: tab) : nil }

    public func sidePanelTabs(for tab: TabInfo) -> [SidePanelTab] {
        guard host != nil else { return [] }
        return Self.panelTabs(for: tab).map { id, title, symbol in
            SidePanelTab(id: id, title: title, symbol: symbol,
                         view: id == "activity" ? AnyView(ActivityPanel(tab: tab).environment(model)) : AnyView(WorkstreamPanel(tab: tab).environment(model)))
        }
    }

    /// Its side-panel tabs for a tab: the workstream (the shared record) and the agent's Activity, for every agent
    /// tab, in a workstream or not.
    static func panelTabs(for tab: TabInfo) -> [(id: String, title: String, symbol: String)] {
        guard tab.isAgent else { return [] }
        return [("workstream", "Workstream", "list.bullet.rectangle"), ("activity", "Activity", "clock.arrow.circlepath")]
    }

    public func viewerAccessory(for tab: TabInfo, item: String) -> AnyView? {
        guard host != nil, model.workstreamID(of: tab) != nil else { return nil }
        return AnyView(PinButton(tab: tab, item: item).environment(model))
    }

    public func title(forLink link: String, in tab: TabInfo) -> String? {
        guard host != nil else { return nil }
        return model.activity(of: model.workstream(for: tab)).artifacts(100).first { $0.artifact.url == link }?.artifact.title
    }

    public func newMenuItems(for group: GroupInfo) -> [ExtensionAction] {
        [ExtensionAction("Workstream…", symbol: "arrow.triangle.branch") { [weak self] in self?.model.newWorkstreamWithWorktree(in: group.id) }]
    }
}

/// ◇ Pin in the viewer's header: pins the file shown to the workstream's Files, or a page or link to its Artifacts.
private struct PinButton: View {
    let tab: TabInfo
    let item: String
    @Environment(WorkstreamsModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let workstream = model.workstream(for: tab)
        let isLink = item.hasPrefix("http")
        let pinned = isLink ? workstream?.pinnedArtifacts?.items.contains { $0.url == item } ?? false
                            : workstream?.files?.items.contains { $0.path == item } ?? false
        Button {
            if isLink {
                let known = model.activity(of: workstream).artifacts(100).first { $0.artifact.url == item }?.artifact
                model.togglePinnedArtifact(known ?? TranscriptFacts.Artifact(url: item, title: ArtifactLinks.title(for: item), at: Date()), in: tab)
            } else {
                model.togglePinned(item, in: tab)
            }
        } label: {
            Text(pinned ? "◆ Pinned" : "◇ Pin").font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(pinned ? Color(hex: 0x3DF2A6) : theme.secondary)
                .padding(.horizontal, 6).frame(height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// How many Memory items a workstream holds before `add_memory` refuses new ones (0: no limit). Kept in the
/// workstreams folder, so every agent's server sees a change at once.
private struct MemoryLimitSetting: View {
    let store: WorkstreamStore
    @State private var limit = WorkstreamStore.Settings.defaultMemoryLimit

    var body: some View {
        Stepper(limit > 0 ? "Memory holds at most \(limit) items per workstream" : "Memory has no limit",
                value: $limit, in: 0...200, step: 5)
            .onAppear { limit = store.settings().memoryLimit ?? WorkstreamStore.Settings.defaultMemoryLimit }
            .onChange(of: limit) { _, value in
                var settings = store.settings()
                guard value != (settings.memoryLimit ?? WorkstreamStore.Settings.defaultMemoryLimit) else { return }
                settings.memoryLimit = value
                try? store.saveSettings(settings)
            }
        Text("An agent adding past the limit is told to remove items first and keep the rest in a notes file.")
            .font(.caption).foregroundStyle(.secondary)
    }
}
