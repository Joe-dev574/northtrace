//
//  DiagnosticsRecorder.swift
//  Core
//
//  Ported from the MetricKit half of Helix 1's Services/HelixMetricsService.swift (Phase 10,
//  file 108b): it receives MetricKit's reports and keeps each one in a `DiagnosticsLog`. Only
//  Apple's MetricKit is used; nothing is uploaded. The system decides when to deliver (daily
//  reports about once a day, problem reports after a crash or hang, often at the next launch).
//
//  It uses `MXMetricManager`, which works on macOS and iOS 26. MetricKit's newer
//  `MetricManager` needs 27; when NorthTrace's minimum reaches 27, switch to it (its reports
//  are Codable and come as async sequences).
//
//  Changes from Helix: no `#available` checks for macOS 12 / iOS 13 (NorthTrace starts at 26),
//  and counts are kept as numbers (`DiagnosticEntry.Problems`) instead of an English summary.
//

import Foundation
import MetricKit

public nonisolated final class DiagnosticsRecorder: NSObject, MXMetricManagerSubscriber, Sendable {
    public let log: DiagnosticsLog

    public init(log: DiagnosticsLog) {
        self.log = log
        super.init()
    }

    /// Starts receiving reports. MetricKit keeps the subscriber for the life of the process;
    /// adding it twice is harmless.
    public func start() {
        MXMetricManager.shared.add(self)
    }

    public func didReceive(_ payloads: [MXMetricPayload]) {
        let now = Date.now
        for payload in payloads {
            log.append(DiagnosticEntry(
                receivedAt: now, kind: .daily,
                periodStart: payload.timeStampBegin, periodEnd: payload.timeStampEnd,
                json: String(data: payload.jsonRepresentation(), encoding: .utf8)))
        }
    }

    public func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let now = Date.now
        for payload in payloads {
            let problems = DiagnosticEntry.Problems(
                crashes: payload.crashDiagnostics?.count ?? 0,
                hangs: payload.hangDiagnostics?.count ?? 0,
                cpuExceptions: payload.cpuExceptionDiagnostics?.count ?? 0,
                diskWriteExceptions: payload.diskWriteExceptionDiagnostics?.count ?? 0)
            log.append(DiagnosticEntry(
                receivedAt: now, kind: .problem, problems: problems,
                periodStart: payload.timeStampBegin, periodEnd: payload.timeStampEnd,
                json: String(data: payload.jsonRepresentation(), encoding: .utf8)))
        }
    }
}
