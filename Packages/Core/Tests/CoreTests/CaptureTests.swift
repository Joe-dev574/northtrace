import Foundation
import SwiftData
import Testing
@testable import Core

struct CaptureTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let mac = DeviceIdentity(id: "mac", name: "Studio Mac")

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    private func capture(_ text: String, kind: CaptureKind = .note, links: [String] = []) -> Capture {
        let capture = Capture(text: text, kind: kind, links: links, deviceName: "iPhone")
        context.insert(capture)
        return capture
    }

    private func picture() -> NoteAttachment {
        NoteAttachment(filename: "photo.jpg", mimeType: "image/jpeg", data: Data([1, 2, 3]))
    }

    @Test func storedValuesNeverChange() {
        #expect(CaptureKind.allCases.map(\.rawValue) == ["idea", "issue", "inspiration", "note"])
        #expect(CaptureKind.defaultKind == .note)
    }

    @Test func theFirstLineIsTheTitleAndTheRestIsTheBody() {
        let item = capture("\n  Widget sizes  \nSmall and medium\nmaybe large")
        #expect(item.titleLine == "Widget sizes")
        #expect(item.body == "Small and medium\nmaybe large")
        #expect(capture("").sortedTitle == "Note")
    }

    @Test func waitingCapturesAreLiveAndNewestFirst() {
        let old = capture("Old"), new = capture("New"), sorted = capture("Sorted")
        old.capturedAt = Date(timeIntervalSince1970: 1)
        new.capturedAt = Date(timeIntervalSince1970: 3)
        sorted.capturedAt = Date(timeIntervalSince1970: 2)
        sorted.discard()
        #expect(Capture.waiting([old, sorted, new]).map(\.text) == ["New", "Old"])
    }

    @Test func keepingAsATaskFilesItAndTrashesTheCapture() {
        let project = Project(title: "App")
        context.insert(project)
        let item = capture("Call the printer\nAsk about card stock", links: ["https://example.com"])
        let task = item.makeTask(in: project)
        #expect(task.title == "Call the printer")
        #expect(task.details == "Ask about card stock\nhttps://example.com")
        #expect(task.project === project)
        #expect(item.isInTrash)
    }

    @Test func aNoteGetsTheTextTheSourceAndThePictures() throws {
        let item = capture("Café idea\nCorner table by the window", links: ["https://a.example", "https://b.example"])
        let photo = picture()
        item.addPicture(photo)
        try context.save()

        let note = item.makeNote(by: mac)
        try context.save()
        #expect(note.title == "Café idea")
        #expect(note.type == .note)
        // Every link stays in the text (the second was lost before 113a); the first is the source.
        #expect(note.content == "Corner table by the window\nhttps://a.example\nhttps://b.example")
        #expect(note.sourceURL == "https://a.example")
        #expect(note.attachments?.first === photo)
        #expect(photo.capture == nil)
        #expect(item.pictures?.isEmpty == true)
        #expect(item.isInTrash)
    }

    /// The capture's pictures cascade; once moved to the note, purging the capture keeps them.
    @Test func purgingASortedCaptureKeepsItsPictures() throws {
        let item = capture("Sketch")
        item.addPicture(picture())
        let note = item.makeNote(by: mac)
        try context.save()

        TrashPurge.emptyTrash(in: context)
        #expect(try context.fetch(FetchDescriptor<Capture>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<NoteAttachment>()).count == 1)
        #expect(note.attachments?.count == 1)
    }

    @Test func aPlanStartsAsAnIdeaWithTheTextAsItsWhat() {
        let plan = capture("Offline mode\nRead notes without a connection", kind: .idea).makePlan()
        #expect(plan.title == "Offline mode")
        #expect(plan.status == .idea)
        #expect(plan.what == "Read notes without a connection")
    }

    /// Helix put an issue's photos in a note the issue pointed to; NorthTrace links it by id.
    @Test func anIssueKeepsItsPicturesInALinkedNote() throws {
        let item = capture("Crash on launch\nAfter the update", kind: .issue)
        item.addPicture(picture())
        let issue = item.makeIssue(by: mac)
        try context.save()

        #expect(issue.title == "Crash on launch")
        let notes = try context.fetch(FetchDescriptor<Note>())
        #expect(notes.count == 1)
        let note = try #require(notes.first)
        #expect(note.attachments?.count == 1)
        #expect(issue.notes.hasPrefix("After the update"))
        #expect(issue.notes.contains("northtrace://note/\(note.id.uuidString)"))
    }

    @Test func anIssueWithoutPicturesMakesNoNote() throws {
        let issue = capture("Typo in Settings", kind: .issue).makeIssue(by: mac)
        #expect(issue.notes.isEmpty)
        #expect(try context.fetch(FetchDescriptor<Note>()).isEmpty)
    }

    @Test func aDuplicateCaptureHandsOverItsPictures() throws {
        let id = UUID()
        let newer = Capture(text: "Same"), older = Capture(text: "Same")
        newer.id = id
        older.id = id
        context.insert(newer)
        context.insert(older)
        older.addPicture(picture())
        newer.updatedAt = .now.addingTimeInterval(60)
        try context.save()

        DuplicateRepair.run(in: context)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<Capture>()).count == 1)
        #expect(newer.pictures?.count == 1)
        #expect(try context.fetch(FetchDescriptor<NoteAttachment>()).count == 1)
    }

    // MARK: - Sorting from the Capture screen (file 112)

    @Test func eachKindSuggestsWhatToMake() {
        #expect(Capture.SortAction.suggested(for: .idea) == .plan)
        #expect(Capture.SortAction.suggested(for: .issue) == .issue)
        #expect(Capture.SortAction.suggested(for: .inspiration) == .note)
        #expect(Capture.SortAction.suggested(for: .note) == .note)
    }

    @Test func sortingMakesTheItemFilesItAndTrashesTheCapture() throws {
        let project = Project(title: "App")
        context.insert(project)
        for action in Capture.SortAction.allCases {
            let item = capture("Login is slow\nOn the second launch", kind: .issue)
            let target = item.sort(as: action, in: project, by: mac)
            #expect(item.isInTrash)
            let record = try #require(target.record(in: context))
            switch record {
            case let task as UserTask: #expect(action == .task); #expect(task.project === project)
            case let note as Note: #expect(action == .note); #expect(note.project === project)
            case let plan as BuildPlan: #expect(action == .plan); #expect(plan.project === project)
            case let issue as IssueLog: #expect(action == .issue); #expect(issue.project === project)
            default: Issue.record("Unexpected \(record) for \(action)")
            }
        }
    }

    @Test func sortingWithoutAProjectLeavesItLoose() throws {
        let target = capture("Read later").sort(as: .note, by: mac)
        let note = try #require(target.record(in: context) as? Note)
        #expect(note.project == nil)
        #expect(note.title == "Read later")
    }

    // MARK: - Making and editing on the phone (file 113)

    @Test func linksAreWebLinksOnlyAndGetHTTPS() {
        #expect(Capture.normalizedLink("apple.com/notes") == "https://apple.com/notes")
        #expect(Capture.normalizedLink(" https://example.org ") == "https://example.org")
        #expect(Capture.normalizedLink("http://a.b/c?d=1") == "http://a.b/c?d=1")
        #expect(Capture.normalizedLink("ftp://example.org") == nil)
        #expect(Capture.normalizedLink("not a link") == nil)
        #expect(Capture.normalizedLink("localhost") == nil)
        #expect(Capture.normalizedLink("") == nil)
    }

    @Test func makingKeepsTrimmedWordsAndOnlyGoodLinksOnce() {
        let made = Capture.make(text: "  Call Sam \n", kind: .idea,
                                links: ["apple.com", "nope", "https://apple.com"], deviceName: "iPhone", in: context)
        #expect(made.text == "Call Sam")
        #expect(made.kind == .idea)
        #expect(made.links == ["https://apple.com"])
        #expect(made.capturedOnDeviceName == "iPhone")
        #expect(!made.addLink("apple.com"))
        made.removeLink("https://apple.com")
        #expect(made.links.isEmpty)
    }

    @Test func aRemovedPictureStaysBehindWhenItsSorted() throws {
        let item = capture("Shelf")
        let kept = item.addPicture(Data([1, 2, 3]), type: .png)
        let removed = item.addPicture(Data([4, 5, 6]), type: .png)
        item.removePicture(removed)
        #expect(item.livePictures.map(\.id) == [kept.id])

        let note = item.makeNote(by: mac)
        #expect((note.attachments ?? []).map(\.id) == [kept.id])
        #expect(removed.isInTrash)
    }

    @Test func anEmptyCaptureIsntWorthSaving() {
        #expect(Capture.isEmpty(text: "  \n", links: [], pictureCount: 0))
        #expect(!Capture.isEmpty(text: "", links: [], pictureCount: 1))
        #expect(!Capture.isEmpty(text: "", links: ["https://a.b"], pictureCount: 0))
        #expect(!Capture.isEmpty(text: "Hi", links: [], pictureCount: 0))
    }

    // MARK: - Pictures in the note's text (file 113a follow-up)

    @Test func withARichBodyTheNoteIsComposeAndItsTextHoldsEveryPicture() throws {
        let item = capture("Shelf\nFrom the shop", links: ["https://a.example", "https://b.example"])
        let one = item.addPicture(Data([1]), type: .png)
        let two = item.addPicture(Data([2]), type: .png)
        var written: (text: String, ids: [UUID])?
        let note = item.makeNote(by: mac) { text, ids in
            written = (text, ids)
            return (content: "BODY", plainText: text)
        }
        #expect(note.type == .compose)
        #expect(note.content == "BODY")
        #expect(written?.ids == [one.id, two.id])
        // Every link stays in the text; the first is also the source.
        #expect(written?.text == "From the shop\nhttps://a.example\nhttps://b.example")
        #expect(note.sourceURL == "https://a.example")
        #expect(Set((note.attachments ?? []).map(\.id)) == [one.id, two.id])
    }

    @Test func anIssuesPictureNoteShowsThemToo() throws {
        let item = capture("Crash on launch", kind: .issue)
        let picture = item.addPicture(Data([1]), type: .png)
        var ids: [UUID] = []
        _ = item.makeIssue(by: mac) { _, pictureIDs in
            ids = pictureIDs
            return (content: "BODY", plainText: "")
        }
        #expect(ids == [picture.id])
        let note = try #require(picture.note)
        #expect(note.type == .compose)
    }
}
