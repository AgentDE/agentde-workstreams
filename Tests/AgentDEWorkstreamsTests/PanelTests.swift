import Foundation
import SwiftUI
import Testing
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
