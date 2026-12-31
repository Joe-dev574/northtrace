import Foundation
import Testing
@testable import Core

struct NavigationTargetTests {

    /// The kinds appear in links people keep, so their names never change.
    @Test func kindNamesNeverChange() {
        #expect(NavigationTarget.Kind.allCases.map(\.rawValue) == [
            "note", "task", "capture", "project", "folder", "plan", "issue", "decision", "release", "constitution",
        ])
    }

    @Test func everyKindRoundTripsThroughItsLink() throws {
        let id = UUID()
        for kind in NavigationTarget.Kind.allCases {
            let target = NavigationTarget(kind: kind, id: id)
            #expect(target.kind == kind)
            #expect(target.id == id)
            let url = try #require(target.url)
            #expect(url.absoluteString == "northtrace://\(kind.rawValue)/\(id.uuidString)")
            #expect(NavigationTarget(url: url) == target)
        }
    }

    @Test func otherLinksAreNotTargets() throws {
        let id = UUID().uuidString
        for text in ["https://note/\(id)", "northtrace://picture/\(id)", "northtrace://note/not-an-id", "northtrace://note"] {
            #expect(NavigationTarget(url: try #require(URL(string: text))) == nil, "\(text)")
        }
        // Case doesn't matter in the scheme or the kind.
        #expect(NavigationTarget(url: try #require(URL(string: "NorthTrace://Plan/\(id)"))) != nil)
    }

    @Test func noteLinksAreTheSameEverywhere() throws {
        let id = UUID()
        let url = try #require(SyncResolver.link(toNote: id))
        #expect(url == NavigationTarget.note(id).url)
        #expect(SyncResolver.noteID(from: url) == id)
        #expect(SyncResolver.noteID(from: try #require(NavigationTarget.task(id).url)) == nil)
    }

    /// The drag payload carries what it is, not just an id.
    @Test func targetsSurviveEncoding() throws {
        let target = NavigationTarget.issue(UUID())
        let data = try JSONEncoder().encode(target)
        #expect(try JSONDecoder().decode(NavigationTarget.self, from: data) == target)
    }
}
