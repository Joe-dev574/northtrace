import Testing
@testable import Core

struct NoteStatsTests {

    @Test func anEmptyNoteHasNothingToRead() {
        let stats = NoteStats(plainText: " \n ")
        #expect(stats.words == 0)
        #expect(stats.readingMinutes == 0)
    }

    @Test func wordsFollowTheSystemsWordBoundaries() {
        #expect(NoteStats(plainText: "Don't stop — keep going.").words == 4)
        #expect(NoteStats(plainText: "one\ntwo\t three").words == 3)
        #expect(NoteStats(plainText: "Plan").characters == 4)
    }

    @Test func readingTimeRoundsUpAndStartsAtOneMinute() {
        #expect(NoteStats(plainText: "Short note").readingMinutes == 1)
        let words = Array(repeating: "word", count: 201).joined(separator: " ")
        #expect(NoteStats(plainText: words).readingMinutes == 2)
    }
}
