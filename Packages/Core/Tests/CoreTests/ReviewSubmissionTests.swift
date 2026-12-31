import Foundation
import SwiftData
import Testing
@testable import Core

struct ReviewSubmissionTests {

    @Test func rejectedThenResubmittedThenApprovedReadsApproved() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let release = Release(version: "1.0", buildNumber: "14")
        container.mainContext.insert(release)
        let first = release.recordSubmission(at: .now.addingTimeInterval(-86_400))
        first.decide(.rejected)
        #expect(release.status == .rejected)

        release.buildNumber = "15"
        let second = release.recordSubmission()
        #expect(second.buildNumber == "15")
        #expect(release.status == .inReview)
        second.decide(.approved)
        #expect(release.status == .approved)
        #expect(release.rejectionCount == 1)
        #expect(release.sortedSubmissions.map(\.buildNumber) == ["15", "14"])
    }

    @Test func decidingSetsTheDateAndBackToInReviewClearsIt() {
        let submission = ReviewSubmission(buildNumber: "1")
        let date = Date(timeIntervalSince1970: 3_000)
        submission.decide(.rejected, at: date)
        #expect(submission.decidedAt == date)
        submission.decide(.inReview)
        #expect(submission.decidedAt == nil)
    }

    @Test func resolvingKeepsTheFirstDateAndReopeningKeepsTheText() {
        let submission = ReviewSubmission(buildNumber: "1")
        let first = Date(timeIntervalSince1970: 1_000)
        submission.resolve(with: "Added the purpose string", at: first)
        submission.resolve(with: "Added the purpose string and replied", at: Date(timeIntervalSince1970: 2_000))
        #expect(submission.resolvedAt == first)
        submission.reopen()
        #expect(submission.resolvedAt == nil)
        #expect(submission.resolution == "Added the purpose string and replied")
    }

    @Test func guidelinesParseFromCommasSemicolonsAndSpaces() {
        #expect(ReviewSubmission.parseGuidelines("2.1, 5.1.1") == ["2.1", "5.1.1"])
        #expect(ReviewSubmission.parseGuidelines(" 4.0; 2.3.10 ") == ["4.0", "2.3.10"])
        #expect(ReviewSubmission.parseGuidelines("") == [])
    }

    /// Helix pluralised "Guideline" by hand in English; now each form is its own translatable string.
    @Test func issueTitleNamesTheGuidelines() {
        let submission = ReviewSubmission(buildNumber: "1")
        #expect(submission.issueTitle == "App Review rejection")
        submission.guidelines = "5.1.1"
        #expect(submission.issueTitle == "App Review: Guideline 5.1.1")
        submission.guidelines = "2.1, 5.1.1"
        #expect(submission.issueTitle == "App Review: Guidelines 2.1, 5.1.1")
    }

    @Test func aRejectionBecomesAHighIssueLinkedToTheReleaseAndProject() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "PulseAnvil")
        let release = Release(version: "1.0")
        context.insert(project)
        context.insert(release)
        release.assign(to: project)
        let submission = release.recordSubmission()
        submission.decide(.rejected)
        submission.guidelines = "5.1.1"
        submission.appleMessage = "Your app requests location without a purpose string."

        let issue = release.makeIssue(from: submission)
        #expect(issue.title == "App Review: Guideline 5.1.1")
        #expect(issue.severity == .high)
        #expect(issue.notes == submission.appleMessage)
        #expect(issue.release === release)
        #expect(issue.project === project)
        #expect(release.issues?.count == 1)
        #expect(project.issues?.count == 1)
    }

    @Test func pastRejectionsComeFromOtherReleasesNewestPerGuideline() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "PulseAnvil")
        context.insert(project)
        let v1 = Release(version: "1.0"), v11 = Release(version: "1.1"), v12 = Release(version: "1.2")
        for release in [v1, v11, v12] {
            context.insert(release)
            release.assign(to: project)
        }

        let old = v1.recordSubmission(at: .now.addingTimeInterval(-90 * 86_400))
        old.guidelines = "2.1, 5.1.1"
        old.decide(.rejected, at: .now.addingTimeInterval(-89 * 86_400))
        let newer = v11.recordSubmission(at: .now.addingTimeInterval(-10 * 86_400))
        newer.guidelines = "2.1"
        newer.decide(.rejected, at: .now.addingTimeInterval(-9 * 86_400))
        let approved = v11.recordSubmission()
        approved.guidelines = "4.0"
        approved.decide(.approved)
        // The release being prepared has its own rejection: not a "past" one.
        let own = v12.recordSubmission()
        own.guidelines = "3.1.1"
        own.decide(.rejected)

        let reminders = PastRejection.reminders(for: v12)
        #expect(reminders.map(\.guideline) == ["2.1", "5.1.1"])
        #expect(reminders.first?.version == "1.1")
    }

    /// Helix filed an uncited rejection under the English word "Unspecified".
    @Test func anUncitedRejectionHasNoGuideline() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        let old = Release(version: "1.0"), current = Release(version: "1.1")
        context.insert(project)
        for release in [old, current] {
            context.insert(release)
            release.assign(to: project)
        }
        old.recordSubmission().decide(.rejected)

        let reminders = PastRejection.reminders(for: current)
        #expect(reminders.count == 1)
        #expect(reminders.first?.guideline == nil)
    }
}
