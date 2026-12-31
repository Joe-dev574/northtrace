//
//  DiagnosticEntry.swift
//  Core
//
//  Ported from the `LogEntry` in Helix 1's Services/HelixMetricsService.swift (Phase 10,
//  file 108b): one report from MetricKit, kept on this device in `DiagnosticsLog`. Changes from
//  Helix:
//  - Each entry has its own id. Helix made one from the second it arrived plus its kind, so two
//    reports delivered together had the same id and SwiftUI's list mixed them up.
//  - A problem report keeps its counts (crashes, hangs, …) as numbers and the period it covers;
//    Settings words them. Helix stored an English summary ("2 crashes, 1 hang") built in code.
//  Dropped: the `custom` kind, which nothing ever wrote.
//

import Foundation

public nonisolated struct DiagnosticEntry: Codable, Equatable, Identifiable, Sendable {

    /// What MetricKit sent. Stored in the log file: raw values never change.
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// The daily performance report (launch time, memory, battery and so on).
        case daily
        /// Crashes, hangs and exceptions, delivered after they happen.
        case problem

        public var displayName: String {
            switch self {
            case .daily: String(localized: "Daily Report", bundle: .module)
            case .problem: String(localized: "Problem Report", bundle: .module)
            }
        }
    }

    /// How many of each problem a problem report holds; all zero for a daily report.
    public struct Problems: Codable, Equatable, Sendable {
        public var crashes = 0
        public var hangs = 0
        public var cpuExceptions = 0
        public var diskWriteExceptions = 0

        public init(crashes: Int = 0, hangs: Int = 0, cpuExceptions: Int = 0, diskWriteExceptions: Int = 0) {
            self.crashes = crashes
            self.hangs = hangs
            self.cpuExceptions = cpuExceptions
            self.diskWriteExceptions = diskWriteExceptions
        }

        public var total: Int { crashes + hangs + cpuExceptions + diskWriteExceptions }
    }

    public var id: UUID
    /// When NorthTrace was given the report (not when the problem happened: see `period`).
    public var receivedAt: Date
    public var kind: Kind
    public var problems: Problems
    /// The time the report covers, as MetricKit stamps it.
    public var periodStart: Date?
    public var periodEnd: Date?
    /// MetricKit's own JSON, exported as it came. `nil` if it wasn't UTF-8.
    public var json: String?

    public init(id: UUID = UUID(), receivedAt: Date, kind: Kind, problems: Problems = Problems(),
                periodStart: Date? = nil, periodEnd: Date? = nil, json: String? = nil) {
        self.id = id
        self.receivedAt = receivedAt
        self.kind = kind
        self.problems = problems
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.json = json
    }
}
