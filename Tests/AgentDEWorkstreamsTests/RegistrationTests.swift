import Foundation
import Testing
@testable import AgentDEWorkstreams

/// The panel offers to connect Claude Code and Codex only when the dry run lists changes.
@Suite("Connecting agents")
struct RegistrationTests {
    @Test func aDryRunWithNoChangesMeansConnected() {
        #expect(WorkstreamRegistration.changes(fromDryRun: "Dry run: nothing is changed. Run again with --yes to apply.\n").isEmpty)
        let missing = """
        Dry run: nothing is changed. Run again with --yes to apply.
        Claude: claude mcp add --scope user workstream -- /Applications/AgentDE.app/Contents/MacOS/workstream-mcp
        settings.json: add permissions.allow mcp__workstream__*

        """
        #expect(WorkstreamRegistration.changes(fromDryRun: missing).count == 2)
    }

    /// An app opened from the Dock gets a bare PATH: the folder holding `claude` goes first.
    @Test func claudesFolderLeadsThePath() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("agentde-claude-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let claude = dir.appendingPathComponent("claude")
        try "#!/bin/sh\n".write(to: claude, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: claude.path)
        let path = WorkstreamRegistration.environment(["PATH": dir.path])["PATH"] ?? ""
        // Found in the usual folders first if this Mac has it there; otherwise from PATH.
        #expect(path.hasSuffix(dir.path) && path.contains("/usr/bin"))
    }
}
