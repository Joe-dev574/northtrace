import Foundation
import SwiftData
import Testing
@testable import Core

/// Making and editing releases from the release screens, and the releases list (file 94).
struct ReleaseEditingTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    private func project(_ title: String) throws -> Project {
        try #require(Project.makeNew(titled: title, context: context))
    }

    @Test func aNewReleaseGetsItsKindsChecklistAndProject() throws {
        let app = try project("NorthTrace")
        let release = try #require(Release.makeNew(version: " 1.0 ", buildNumber: " ", kind: .firstRelease,
                                                   project: app, context: context))
        #expect(release.version == "1.0")
        #expect(release.buildNumber == "1")
        #expect(release.project === app)
        #expect(release.checklistProgress.total == ReleaseChecklistTemplate.titles(for: .firstRelease).count)
        #expect(Release.makeNew(version: "  ", kind: .update, context: context) == nil)
    }

    @Test func theSuggestedVersionFollowsTheNewestLiveRelease() throws {
        let app = try project("NorthTrace")
        _ = Release.makeNew(version: "1.0", kind: .firstRelease, project: app, context: context)
        let trashed = try #require(Release.makeNew(version: "1.4", kind: .update, project: app, context: context))
        trashed.moveToTrash()
        #expect(Release.suggestedVersion(in: app, kind: .update) == "1.1.0")
        #expect(Release.suggestedVersion(in: app, kind: .hotfix) == "1.0.1")
        #expect(Release.suggestedVersion(in: nil, kind: .firstRelease) == "1.0")
    }

    @Test func editsStampOnlyWhenSomethingChanges() throws {
        let release = try #require(Release.makeNew(version: "1.0", kind: .firstRelease, context: context))
        let earlier = Date(timeIntervalSince1970: 1_000)
        release.setKind(.update, at: earlier)
        #expect(release.kind == .update)
        #expect(release.updatedAt == earlier)
        release.setKind(.update, at: .now)
        #expect(release.updatedAt == earlier)
    }

    @Test func attachablePlansSkipIdeasOtherReleasesAndTheTrash() throws {
        let app = try project("NorthTrace")
        let release = try #require(Release.makeNew(version: "1.1", kind: .update, project: app, context: context))
        let other = try #require(Release.makeNew(version: "1.0", kind: .firstRelease, context: context))
        let mine = BuildPlan(title: "Mine", status: .shipped)
        let loose = BuildPlan(title: "Loose", status: .building)
        let idea = BuildPlan(title: "Idea", status: .idea)
        let taken = BuildPlan(title: "Taken", status: .shipped)
        let gone = BuildPlan(title: "Gone", status: .shipped)
        [mine, loose, idea, taken, gone].forEach(context.insert)
        mine.assign(to: app)
        other.include(taken)
        gone.moveToTrash()
        let titles = release.attachablePlans(from: [loose, idea, taken, gone, mine]).map(\.title)
        #expect(titles.first == "Mine")
        #expect(Set(titles) == ["Mine", "Loose"])
    }

    @Test func whatsNewIsDraftedFromTheLivePlans() throws {
        let release = try #require(Release.makeNew(version: "1.1", kind: .update, context: context))
        let sync = BuildPlan(title: "Sync", status: .shipped)
        let themes = BuildPlan(title: "Themes", status: .shipped)
        [sync, themes].forEach(context.insert)
        release.include(themes)
        release.include(sync)
        themes.moveToTrash()
        release.draftWhatsNew()
        #expect(release.whatsNew == WhatsNewDraft.draft(fromPlanTitles: ["Sync"]))
    }

    @Test func checklistItemsAreTrimmedAndTrashedOnesDontCount() throws {
        let release = try #require(Release.makeNew(version: "1.1", kind: .hotfix, context: context))
        let before = release.checklistProgress.total
        let item = try #require(release.makeChecklistItem(titled: "  Check sync "))
        #expect(item.title == "Check sync")
        #expect(release.makeChecklistItem(titled: " ") == nil)
        #expect(release.checklistProgress.total == before + 1)
        item.moveToTrash()
        #expect(release.checklistProgress.total == before)
    }

    @Test func submissionEditsStampTheSubmission() throws {
        let release = try #require(Release.makeNew(version: "1.0", kind: .firstRelease, context: context))
        let submission = release.recordSubmission()
        let later = Date(timeIntervalSinceNow: 60)
        submission.setGuidelines("2.1, 5.1.1", at: later)
        #expect(submission.guidelineList == ["2.1", "5.1.1"])
        #expect(submission.updatedAt == later)
    }

    @Test func theListGroupsByProjectWithNoProjectLast() throws {
        let zeta = try project("Zeta")
        let alpha = try project("Alpha")
        let first = try #require(Release.makeNew(version: "1.0", kind: .firstRelease, project: zeta, context: context))
        let second = try #require(Release.makeNew(version: "1.1", kind: .update, project: zeta, context: context))
        let third = try #require(Release.makeNew(version: "2.0", kind: .update, project: alpha, context: context))
        let loose = try #require(Release.makeNew(version: "0.9", kind: .firstRelease, context: context))
        let all = [first, second, third, loose]

        let groups = ReleaseListing.groups(all)
        #expect(groups.map { $0.project?.title } == ["Alpha", "Zeta", nil])
        #expect(groups[1].releases.map(\.version) == ["1.1", "1.0"])
        #expect(ReleaseListing.groups(all, projectID: zeta.id).flatMap(\.releases).count == 2)
        #expect(ReleaseListing.groups(all, query: "zeta 1.1").flatMap(\.releases).map(\.version) == ["1.1"])
    }
}
