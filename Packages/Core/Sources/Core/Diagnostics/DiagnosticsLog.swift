//
//  DiagnosticsLog.swift
//  Core
//
//  Ported from Helix 1's Services/HelixMetricsService.swift (Phase 10, file 108b): the reports
//  MetricKit gives NorthTrace, kept newest first in one JSON file in this device's Application
//  Support folder (`NorthTrace/diagnostics.json`), at most `capacity` of them, so people can
//  export them for a bug report. Nothing here, or anywhere in NorthTrace, sends them anywhere.
//  The file is per device and never synced. Changes from Helix:
//  - The log is its own type, separate from the MetricKit recorder (`DiagnosticsRecorder`), so
//    tests use a temporary folder and Settings reads it without starting anything.
//  - Reads and writes take a lock and can run on any thread: MetricKit calls in off the main
//    actor, and Settings reads the file in the background. Helix sent every write through the
//    main actor and then a serial queue, and read on the main thread.
//  - A file that can't be read is logged, not silently treated as empty.
//

import Design
import Foundation
import OSLog
import Synchronization

public nonisolated final class DiagnosticsLog: Sendable {
    /// The most reports kept; the oldest go first. A crash from last week is worth more than
    /// one from months ago, and the file stays small.
    public static let capacity = 100

    public static let fileName = "diagnostics.json"

    /// Where the reports are kept.
    public let fileURL: URL

    /// Guards the file: appends from MetricKit and reads from Settings can overlap.
    private let lock = Mutex(())

    /// - Parameter directory: the folder for the file, created if needed.
    public init(directory: URL) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            // Reports just won't be kept; nothing else depends on them.
            AppLog.diagnostics.error("Couldn't create the diagnostics folder: \(error.localizedDescription, privacy: .public)")
        }
        fileURL = directory.appending(path: Self.fileName)
    }

    /// The log in this device's Application Support folder (inside the app's own container).
    public static func standard() -> DiagnosticsLog {
        let base = URL.applicationSupportDirectory
        return DiagnosticsLog(directory: base.appending(path: "NorthTrace", directoryHint: .isDirectory))
    }

    /// Every kept report, newest first.
    public func entries() -> [DiagnosticEntry] {
        lock.withLock { _ in read() }
    }

    /// Keeps a report, dropping the oldest past `capacity`.
    public func append(_ entry: DiagnosticEntry) {
        lock.withLock { _ in
            var entries = read()
            entries.insert(entry, at: 0)
            write(Array(entries.prefix(Self.capacity)))
        }
    }

    /// Removes every kept report.
    public func clear() {
        lock.withLock { _ in
            guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return }
            do {
                try FileManager.default.removeItem(at: fileURL)
            } catch {
                AppLog.diagnostics.error("Couldn't clear diagnostics: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// The file's bytes, for Export; `nil` when nothing is kept.
    public func exportData() -> Data? {
        lock.withLock { _ in
            try? Data(contentsOf: fileURL)
        }
    }

    // MARK: - File

    private func read() -> [DiagnosticEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return [] }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([DiagnosticEntry].self, from: Data(contentsOf: fileURL))
        } catch {
            // The next append starts the file again: these are reports, not people's data.
            AppLog.diagnostics.error("Couldn't read diagnostics: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    private func write(_ entries: [DiagnosticEntry]) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(entries).write(to: fileURL, options: .atomic)
        } catch {
            AppLog.diagnostics.error("Couldn't save diagnostics: \(error.localizedDescription, privacy: .public)")
        }
    }
}
