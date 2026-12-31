import Foundation
import SwiftData
import Testing
@testable import Core

struct ReleaseEnumTests {

    @Test func storedValuesNeverChange() {
        #expect(ReleaseKind.allCases.map(\.rawValue) == ["firstRelease", "update", "hotfix"])
        #expect(ReleaseStage.allCases.map(\.rawValue) == ["preparing", "beta", "readyToSubmit"])
        #expect(ReviewOutcome.allCases.map(\.rawValue) == ["inReview", "approved", "rejected", "metadataRejected"])
    }

    @Test func statusComesFromTheStageUntilReleased() {
        #expect(ReleaseStatus.derive(stage: .preparing, releasedAt: nil) == .preparing)
        #expect(ReleaseStatus.derive(stage: .beta, releasedAt: nil) == .beta)
        #expect(ReleaseStatus.derive(stage: .readyToSubmit, releasedAt: nil) == .readyToSubmit)
        #expect(ReleaseStatus.derive(stage: .beta, releasedAt: .now) == .released)
    }

    @Test func statusFollowsTheLatestReviewAndReleasedWins() {
        #expect(ReleaseStatus.derive(stage: .readyToSubmit, releasedAt: nil, latestOutcome: .inReview) == .inReview)
        #expect(ReleaseStatus.derive(stage: .readyToSubmit, releasedAt: nil, latestOutcome: .rejected) == .rejected)
        #expect(ReleaseStatus.derive(stage: .readyToSubmit, releasedAt: nil, latestOutcome: .metadataRejected) == .rejected)
        #expect(ReleaseStatus.derive(stage: .readyToSubmit, releasedAt: nil, latestOutcome: .approved) == .approved)
        #expect(ReleaseStatus.derive(stage: .beta, releasedAt: .now, latestOutcome: .rejected) == .released)
        #expect(ReleaseStatus.inReview.needsAttention && ReleaseStatus.rejected.needsAttention)
        #expect(!ReleaseStatus.approved.needsAttention)
    }

    /// The waiting outcome is shown and stored under one name now (Helix stored "Pending").
    @Test func inReviewReadsTheSameEverywhere() {
        #expect(ReviewOutcome.inReview.displayName == ReleaseStatus.inReview.displayName)
    }
}

struct SemanticVersionTests {

    @Test func comparesNumericallyWithMissingPartsAsZero() {
        #expect(SemanticVersion("1.10") > SemanticVersion("1.9"))
        #expect(SemanticVersion("1.2") == SemanticVersion("1.2.0"))
        #expect(SemanticVersion("2.0") > SemanticVersion("1.99.99"))
        #expect(SemanticVersion("1.0.1") > SemanticVersion("1.0"))
        #expect(SemanticVersion("2.0 beta") == SemanticVersion("2.0"))
    }

    @Test func bumpingFollowsTheKind() {
        let version = SemanticVersion("1.2.3")
        #expect(version.bumped(for: .update).description == "1.3.0")
        #expect(version.bumped(for: .hotfix).description == "1.2.4")
        #expect(version.bumped(for: .firstRelease).description == "1.0")
        #expect(SemanticVersion("1.2").bumped(for: .hotfix).description == "1.2.1")
    }

    @Test func suggestionUsesTheNewestExistingVersion() {
        #expect(SemanticVersion.suggested(after: [], kind: .firstRelease) == "1.0")
        #expect(SemanticVersion.suggested(after: ["1.0", "1.1", "1.0.1"], kind: .update) == "1.2.0")
        #expect(SemanticVersion.suggested(after: ["1.1"], kind: .hotfix) == "1.1.1")
    }
}

struct ReleaseTests {

    @Test func eachKindSeedsItsOwnChecklistOnce() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        for kind in ReleaseKind.allCases {
            let release = Release(version: "1.0", kind: kind)
            context.insert(release)
            release.seedChecklist()
            #expect(release.sortedChecklist.map(\.title) == ReleaseChecklistTemplate.titles(for: kind))
            release.seedChecklist()
            #expect(release.checklist?.count == ReleaseChecklistTemplate.titles(for: kind).count)
        }
    }

    @Test func tickingAnItemTouchesTheRelease() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let release = Release(version: "1.0", kind: .hotfix)
        context.insert(release)
        release.seedChecklist()
        let tickedAt = Date(timeIntervalSince1970: 5_000)
        release.sortedChecklist.first?.setDone(true, at: tickedAt)
        #expect(release.checklistProgress.done == 1)
        #expect(release.checklistProgress.total == 4)
        #expect(release.updatedAt == tickedAt)
    }

    @Test func stageAndReleasedGoThroughTheModel() {
        let release = Release(version: "1.0")
        let date = Date(timeIntervalSince1970: 7_000)
        release.setStage(.beta, at: date)
        #expect(release.status == .beta)
        #expect(release.updatedAt == date)
        release.markReleased(at: date)
        #expect(release.status == .released)
        release.markNotReleased()
        #expect(release.status == .beta)
    }

    @Test func whatsNewDraftsOneBulletPerPlanAndKnowsTheLimit() {
        #expect(WhatsNewDraft.draft(fromPlanTitles: ["Dark mode", "  ", "Widgets "]) == "• Dark mode\n• Widgets")
        #expect(!WhatsNewDraft.isOverLimit(String(repeating: "a", count: 4_000)))
        #expect(WhatsNewDraft.isOverLimit(String(repeating: "a", count: 4_001)))
    }

    @Test func newestVersionSortsFirst() {
        let releases = ["1.0", "1.10", "1.2"].map { Release(version: $0) }
        #expect(releases.sorted(by: Release.newestFirst).map(\.version) == ["1.10", "1.2", "1.0"])
    }

    @Test func headlineIsTheFirstLineWithoutItsBullet() {
        let release = Release(version: "1.1")
        #expect(release.whatsNewHeadline == nil)
        release.whatsNew = "\n  • Dark mode\n• Widgets"
        #expect(release.whatsNewHeadline == "Dark mode")
        release.whatsNew = "- Faster sync"
        #expect(release.whatsNewHeadline == "Faster sync")
    }

    @Test func releaseNotesKeepInternalNotesPrivateUnlessAsked() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "PulseAnvil")
        let plan = BuildPlan(title: "Widgets")
        let release = Release(version: "1.1", buildNumber: "14", kind: .update)
        context.insert(project)
        context.insert(plan)
        context.insert(release)
        release.assign(to: project)
        release.include(plan)
        release.whatsNew = "• Widgets"
        release.internalNotes = "Migrated store"

        let publicNotes = release.releaseNotesMarkdown(includeInternalNotes: false)
        #expect(publicNotes.hasPrefix("# PulseAnvil 1.1\n"))
        #expect(publicNotes.contains("Update · build 14"))
        #expect(publicNotes.contains("## What's New\n• Widgets"))
        #expect(publicNotes.contains("## Build Plans\n- Widgets"))
        #expect(!publicNotes.contains("Migrated store"))
        #expect(release.releaseNotesMarkdown(includeInternalNotes: true).contains("## Internal Notes\nMigrated store"))
    }

    @Test func linksSetBothSidesAndAPlanMovesBetweenReleases() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "Widgets")
        let first = Release(version: "1.0")
        let second = Release(version: "1.1")
        context.insert(plan)
        context.insert(first)
        context.insert(second)

        first.include(plan)
        second.include(plan)
        try context.save()
        #expect(plan.release === second)
        #expect(first.plans?.isEmpty == true)
        #expect(second.plans?.count == 1)

        second.exclude(plan)
        #expect(plan.release == nil)
        #expect(second.plans?.isEmpty == true)
    }

    @Test func purgingAReleaseRemovesItsPartsButKeepsPlansAndIssues() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "Survivor")
        let release = Release(version: "1.0", kind: .hotfix)
        context.insert(plan)
        context.insert(release)
        release.include(plan)
        release.seedChecklist()
        let submission = release.recordSubmission()
        submission.decide(.rejected)
        release.makeIssue(from: submission)
        try context.save()

        context.delete(release)
        try context.save()

        #expect(try context.fetch(FetchDescriptor<BuildPlan>()).map(\.title) == ["Survivor"])
        #expect(plan.release == nil)
        #expect(try context.fetch(FetchDescriptor<ReleaseChecklistItem>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<ReviewSubmission>()).isEmpty)
        let issues = try context.fetch(FetchDescriptor<IssueLog>())
        #expect(issues.count == 1)
        #expect(issues.first?.release == nil)
    }
}
