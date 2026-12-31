import Foundation
import Testing
@testable import Core

/// The diagnostics file (file 108b), ported from Helix's HelixMetricsServiceTests. MetricKit
/// only delivers in real use, so these drive `append` directly.
struct DiagnosticsLogTests {

    private func makeLog() -> DiagnosticsLog {
        DiagnosticsLog(directory: FileManager.default.temporaryDirectory
            .appending(path: "DiagnosticsLogTests-\(UUID().uuidString)", directoryHint: .isDirectory))
    }

    private func entry(_ second: Int, kind: DiagnosticEntry.Kind = .problem) -> DiagnosticEntry {
        DiagnosticEntry(receivedAt: Date(timeIntervalSince1970: 1_800_000_000 + Double(second)),
                        kind: kind, problems: .init(crashes: second), json: "{\"n\":\(second)}")
    }

    @Test func aNewLogIsEmpty() {
        let log = makeLog()
        #expect(log.entries().isEmpty)
        #expect(log.exportData() == nil)
    }

    @Test func entriesAreKeptNewestFirstAcrossInstances() {
        let log = makeLog()
        for second in 0..<3 { log.append(entry(second)) }

        let reopened = DiagnosticsLog(directory: log.fileURL.deletingLastPathComponent())
        #expect(reopened.entries().map(\.problems.crashes) == [2, 1, 0])
        #expect(reopened.entries().first?.json == "{\"n\":2}")
    }

    @Test func theOldestGoPastTheCapacity() {
        let log = makeLog()
        let count = DiagnosticsLog.capacity + 25
        for second in 0..<count { log.append(entry(second)) }

        let entries = log.entries()
        #expect(entries.count == DiagnosticsLog.capacity)
        #expect(entries.first?.problems.crashes == count - 1)
        #expect(entries.last?.problems.crashes == 25)
    }

    @Test func reportsArrivingTogetherKeepTheirOwnIDs() {
        // Helix's ids came from the arrival second and kind, so these two collided.
        let log = makeLog()
        log.append(entry(0))
        log.append(entry(0))
        let ids = log.entries().map(\.id)
        #expect(Set(ids).count == 2)
    }

    @Test func clearRemovesEverything() {
        let log = makeLog()
        log.append(entry(0))
        #expect(log.exportData() != nil)

        log.clear()
        #expect(log.entries().isEmpty)
        #expect(log.exportData() == nil)
        log.clear() // Clearing an empty log is fine.
    }

    @Test func anUnreadableFileReadsAsEmptyAndStartsAgain() throws {
        let log = makeLog()
        try Data("not json".utf8).write(to: log.fileURL)
        #expect(log.entries().isEmpty)

        log.append(entry(1))
        #expect(log.entries().count == 1)
    }

    @Test func kindsRoundTripAndTheirRawValuesNeverChange() {
        let log = makeLog()
        log.append(entry(0, kind: .daily))
        log.append(entry(1, kind: .problem))
        #expect(log.entries().map(\.kind) == [.problem, .daily])
        #expect(DiagnosticEntry.Kind.allCases.map(\.rawValue) == ["daily", "problem"])
    }

    @Test func problemsAddUp() {
        let problems = DiagnosticEntry.Problems(crashes: 2, hangs: 1, cpuExceptions: 0, diskWriteExceptions: 3)
        #expect(problems.total == 6)
        #expect(DiagnosticEntry.Problems().total == 0)
    }
}
