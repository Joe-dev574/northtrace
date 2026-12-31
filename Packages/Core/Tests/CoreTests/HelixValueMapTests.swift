import Foundation
import Testing
@testable import Core

/// Locks the mapping from Helix 1's stored values (decision C30ACB09).
struct HelixValueMapTests {

    @Test func noteTypes() {
        #expect(HelixValueMap.noteType("Compose") == .compose)
        #expect(HelixValueMap.noteType("Meeting") == .compose)
        #expect(HelixValueMap.noteType("Brainstorm") == .brainstorm)
        #expect(HelixValueMap.noteType("Update") == .note)
        #expect(HelixValueMap.noteType("Daily") == .note)
        #expect(HelixValueMap.noteType("Bookmark") == .compose)
        #expect(HelixValueMap.isRichText(noteType: "Meeting"))
        #expect(!HelixValueMap.isRichText(noteType: "Update"))
    }

    @Test func planStages() {
        let map = ["Idea": BuildStatus.idea, "Draft": .shaping, "Active": .building,
                   "Hardening": .hardening, "Paused": .paused, "Shipped": .shipped]
        for (raw, status) in map { #expect(HelixValueMap.planStatus(raw) == status) }
        #expect(HelixValueMap.planStatus("???") == .defaultStatus)
    }

    @Test func statusesAndOutcomes() {
        #expect(HelixValueMap.decisionStatus("Active") == .inEffect)
        #expect(HelixValueMap.decisionStatus("Superseded") == .replaced)
        #expect(HelixValueMap.decisionStatus("Revoked") == .withdrawn)
        #expect(HelixValueMap.issueStatus("Open") == .open)
        #expect(HelixValueMap.issueStatus("Investigating") == .investigating)
        #expect(HelixValueMap.issueStatus("Resolved") == .resolved)
        #expect(HelixValueMap.reviewOutcome("Pending") == .inReview)
        #expect(HelixValueMap.reviewOutcome("Metadata Rejected") == .metadataRejected)
        #expect(HelixValueMap.releaseKind("First Release") == .firstRelease)
        #expect(HelixValueMap.releaseKind("Hotfix") == .hotfix)
        #expect(HelixValueMap.releaseStage("Ready to Submit") == .readyToSubmit)
        #expect(HelixValueMap.releaseStage("Preparing") == .preparing)
    }

    @Test func numbersKeepTheirMeaning() {
        #expect(HelixValueMap.priority(1) == .urgent)
        #expect(HelixValueMap.priority(4) == .low)
        #expect(HelixValueMap.priority(9) == .defaultPriority)
        #expect(HelixValueMap.severity(1) == .critical)
        #expect(HelixValueMap.severity(0) == .defaultSeverity)
    }

    @Test func captureKindsAndHardeningKeys() {
        #expect(HelixValueMap.captureKind("inspiration") == .inspiration)
        #expect(HelixValueMap.captureKind(nil) == .defaultKind)
        // Helix 1's HardeningKey raw values must match NorthTrace's HardeningCheck cases.
        let helixKeys = ["allTestsPass", "voiceOver", "dynamicType", "contrast", "themes", "performance", "noUrgentIssues"]
        #expect(helixKeys.compactMap(HelixValueMap.hardeningCheck) == HardeningCheck.allCases)
    }

    @Test func dailyKeysBecomeDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Chicago"))
        let day = try #require(HelixValueMap.day(fromDailyKey: "2026-11-16", calendar: calendar))
        #expect(Note.dailyKey(for: day, calendar: calendar) == "2026-11-16")
        #expect(HelixValueMap.day(fromDailyKey: "2026-02-30", calendar: calendar) == nil)
        #expect(HelixValueMap.day(fromDailyKey: "Monday", calendar: calendar) == nil)
    }
}

struct HelixNoteTextTests {

    @Test func commentsAreSplitFromTheBody() {
        let content = "Hello world\nHELIX_COMMENTS:[{\"location\":6,\"length\":5,\"text\":\"Which one?\"}]"
        let (body, comments) = HelixNoteText.splitComments(content)
        #expect(body == "Hello world")
        #expect(comments == [HelixNoteText.Comment(location: 6, length: 5, text: "Which one?")])
        #expect(HelixNoteText.splitComments("No comments").comments.isEmpty)
    }

    @Test func markdownPicturesBecomeLinksByID() {
        let id = UUID()
        let text = HelixNoteText.markdown(from: "Look:\n[helix-image:\(id.uuidString)]\nNice")
        #expect(text == "Look:\n![](northtrace://picture/\(id.uuidString))\nNice")
        #expect(HelixNoteText.pictureIDs(in: "[helix-image:\(id.uuidString)]") == [id])
    }

    @Test func markdownCommentsMoveToTheEnd() {
        let content = "Ship the café menu\nHELIX_COMMENTS:[{\"location\":9,\"length\":4,\"text\":\"Spell it right\"}]"
        let text = HelixNoteText.markdown(from: content)
        #expect(text.hasPrefix("Ship the café menu\n\n## Comments\n\n"))
        #expect(text.hasSuffix("- “café”: Spell it right"))
    }

    @Test func captureTextDropsHelixMarkers() {
        let notes = "Ask about card stock\nhelix-capture-kind://idea\nhelix-capture-file://a.jpg\nhelix://note/123"
        #expect(HelixNoteText.captureText(title: "Printer", notes: notes) == "Printer\nAsk about card stock")
        #expect(HelixNoteText.captureText(title: "Printer", notes: "helix-capture-kind://idea") == "Printer")
    }
}
