import AgentDEKit
import AppKit
import SwiftUI

/// Connecting Claude Code, Codex and Antigravity to the workstream server, from the app: its bundled register-workstream.sh,
/// run as a dry run (at launch) to see what's missing, then for real when you click Connect and confirm the
/// changes. It edits their global config, so it never runs without that click.
enum WorkstreamRegistration {
    enum Status: Equatable {
        case unknown, connected, unavailable
        /// What would change: one line each, as the script says it.
        case needed([String])
    }

    /// The script inside this app (a download has no checkout); it registers the app it's in.
    static var script: String? { Bundle.main.path(forResource: "register-workstream", ofType: "sh") }

    /// The dry run's lines after its header, less its notes: the changes still to make. None means connected.
    static func changes(fromDryRun output: String) -> [String] {
        output.split(separator: "\n").map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !$0.hasPrefix("Dry run:") && !$0.hasPrefix("Note:") }
    }

    /// An app opened from the Dock doesn't get your shell's PATH: `claude` is found where it's usually installed.
    static func environment(_ base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var env = base
        var folders = ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        if let claude = Tools.find("claude", environment: base) { folders.insert((claude as NSString).deletingLastPathComponent, at: 0) }
        env["PATH"] = (folders + [base["PATH"] ?? ""]).filter { !$0.isEmpty }.joined(separator: ":")
        return env
    }

    /// Runs the script (`--yes` to apply). Blocking: call it off the main thread.
    static func run(apply: Bool) -> (ok: Bool, output: String) {
        guard let script else { return (false, "This build has no register-workstream.sh.") }
        let process = Process(), out = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [script] + (apply ? ["--yes"] : [])
        process.environment = environment()
        process.standardOutput = out
        process.standardError = out
        guard (try? process.run()) != nil else { return (false, "Couldn't run register-workstream.sh.") }
        let data = out.fileHandleForReading.readDataToEndOfFile()   // small: a few lines
        process.waitUntilExit()
        return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
    }

    static func check() -> Status {
        guard script != nil else { return .unavailable }
        let result = run(apply: false)
        guard result.ok else { return .unavailable }
        let changes = changes(fromDryRun: result.output)
        return changes.isEmpty ? .connected : .needed(changes)
    }
}

extension WorkstreamsModel {
    func checkRegistration() {
        registrationCheckedAt = Date()
        if registrationObserver == nil {
            // Connect can also be done from a terminal (register-workstream.sh --yes): while the card shows, look
            // again when the app comes to the front, at most every 30 s (the dry run asks `claude mcp get`).
            registrationObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                                                          object: nil, queue: .main) { [weak self] _ in
                guard let self, case .needed = self.registration, Date().timeIntervalSince(self.registrationCheckedAt) > 30 else { return }
                self.checkRegistration()
            }
        }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let status = WorkstreamRegistration.check()
            DispatchQueue.main.async { self?.registration = status }
        }
    }

    /// Shows what Connect changes and applies it on your OK; then checks again.
    func connectAgents() {
        guard case .needed(let changes) = registration else { return }
        let alert = NSAlert()
        alert.messageText = "Connect your agents (Claude Code, Codex, Antigravity)?"
        alert.informativeText = "This adds the workstream MCP server (and agentde-msg, for messages between agents, when the app has it), "
            + "allow rules for their tools and their hooks to Claude Code, Codex and Antigravity. "
            + "Settings are backed up first, and it does nothing outside \(AppBrand.name) tabs.\n\n" + changes.prefix(12).joined(separator: "\n")
        alert.addButton(withTitle: "Connect")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = WorkstreamRegistration.run(apply: true)
            let status = WorkstreamRegistration.check()
            DispatchQueue.main.async {
                self?.registration = status
                DebugLog.log("register-workstream: \(result.ok ? "ok" : "failed"): \(result.output.suffix(300))", "workstream")
                if !result.ok || status != .connected {
                    self?.host.showProblem("Couldn't connect your agents",
                                           "register-workstream.sh said: \(result.output.suffix(400)) Is `claude` installed?")
                }
            }
        }
    }
}

/// The panel's one-line offer, shown only while something is missing.
struct ConnectAgentsCard: View {
    @Environment(WorkstreamsModel.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        if case .needed = store.registration {
            HStack(spacing: 10) {
                Image(systemName: "link").foregroundStyle(theme.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect your agents").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.text)
                    Text("Agents fill in this panel through the workstream MCP server.").font(.system(size: 11)).foregroundStyle(theme.secondary)
                }
                Spacer(minLength: 8)
                Button("Connect…") { store.connectAgents() }.controlSize(.small)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(theme.hover))
            .padding(.horizontal, 10).padding(.top, 8)
        }
    }
}

/// The same in Settings → Extensions → Workstreams, with the state when connected.
struct ConnectAgentsSetting: View {
    let model: WorkstreamsModel

    var body: some View {
        switch model.registration {
        case .connected: Label("Claude Code, Codex and Antigravity are connected", systemImage: "checkmark.circle")
        case .needed: HStack { Text("Claude Code, Codex and Antigravity aren't connected yet"); Spacer(); Button("Connect…") { model.connectAgents() } }
        case .unavailable: Text("Connecting needs register-workstream.sh, which this build doesn't have").foregroundStyle(.secondary)
        case .unknown: Text("Checking your agents…").foregroundStyle(.secondary)
        }
    }
}
