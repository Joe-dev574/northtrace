//
//  ConnectorArguments.swift
//  Connector
//
//  Typed access to a tool call's JSON arguments, ported from the `Arguments` struct in Helix 1's
//  Services/HelixConnectorTools.swift (Phase 9, file 102). Changes from Helix:
//  - Errors are `ConnectorToolError.failed` with a message Claude can act on; "must be an id
//    from NorthTrace".
//  - Dates are read as yyyy-MM-dd in the person's calendar at noon, as in Helix, but with a
//    fixed ISO format style instead of a DateFormatter made on every call.
//  - For the write tools (file 103): choices accept the stored name or the name people see
//    (`choice`), an empty string clears a link or date, and a task's due time defaults to
//    `DueDateParser.defaultHour`, as in the app.
//

import Core
import Foundation

public nonisolated struct ConnectorArguments {
    private let raw: [String: Any]

    public init(_ raw: [String: Any]) { self.raw = raw }

    /// A trimmed string, or `nil` when it's missing or blank.
    public func string(_ key: String) -> String? {
        guard let value = raw[key] as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func requiredString(_ key: String) throws -> String {
        guard let value = string(key) else { throw ConnectorToolError.failed("Missing \(key).") }
        return value
    }

    public func requiredUUID(_ key: String) throws -> UUID {
        guard let value = try optionalUUID(key) else { throw ConnectorToolError.failed("Missing \(key).") }
        return value
    }

    public func optionalUUID(_ key: String) throws -> UUID? {
        guard let text = string(key) else { return nil }
        guard let id = UUID(uuidString: text) else {
            throw ConnectorToolError.failed("\(key) must be an id from NorthTrace.")
        }
        return id
    }

    /// A whole number between 1 and `max`; `value` when it's missing.
    public func int(_ key: String, default value: Int, max: Int) -> Int {
        guard let number = raw[key] as? NSNumber else { return value }
        return Swift.min(Swift.max(number.intValue, 1), max)
    }

    public func bool(_ key: String) -> Bool { (raw[key] as? Bool) ?? false }

    public func optionalBool(_ key: String) -> Bool? { raw[key] as? Bool }

    public func stringArray(_ key: String) -> [String] { (raw[key] as? [String]) ?? [] }

    /// The untouched value, so a tool can tell "set to empty" from "not given".
    public func rawValue(_ key: String) -> Any? { raw[key] }

    /// A date argument: absent gives `nil`; an empty string gives `.some(nil)` (clear the date).
    public func optionalDate(_ key: String, calendar: Calendar = .current) throws -> Date?? {
        guard let text = raw[key] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .some(nil) }
        let parts = trimmed.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)),
              calendar.component(.day, from: date) == parts[2] else {
            throw ConnectorToolError.failed("\(key) must be a date like 2026-12-01.")
        }
        // Noon, so the date doesn't move a day across time zones.
        return .some(date)
    }

    // MARK: - Write tools

    /// The string as sent, trimmed, even when empty: `nil` only when it's missing, so a tool
    /// can tell "set to empty" from "leave alone".
    public func text(_ key: String) -> String? {
        (raw[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The string as sent, untouched (note text keeps its spacing); `nil` when missing.
    public func untrimmedText(_ key: String) -> String? { raw[key] as? String }

    /// An id that may be cleared: missing gives `nil`, an empty string gives `.some(nil)`.
    public func clearableUUID(_ key: String) throws -> UUID?? {
        guard let text = text(key) else { return nil }
        if text.isEmpty { return .some(nil) }
        return .some(try requiredUUID(key))
    }

    /// Ids in a list argument; any that isn't an id is refused.
    public func uuidArray(_ key: String) throws -> [UUID] {
        try stringArray(key).map { text in
            guard let id = UUID(uuidString: text.trimmingCharacters(in: .whitespaces)) else {
                throw ConnectorToolError.failed("\(key) must hold ids from NorthTrace.")
            }
            return id
        }
    }

    /// One of `options`, matched by any of its `names` ignoring case, spaces, dashes and
    /// underscores, so "ready_to_submit", "readyToSubmit" and "Ready to Submit" all match.
    /// `nil` when missing; refused, listing the first name of each, when nothing matches.
    public func choice<Option>(_ key: String, _ options: [Option], names: (Option) -> [String]) throws -> Option? {
        guard let text = string(key) else { return nil }
        let wanted = Self.folded(text)
        if let match = options.first(where: { names($0).contains { Self.folded($0) == wanted } }) { return match }
        let allowed = options.compactMap { names($0).first }.joined(separator: ", ")
        throw ConnectorToolError.failed("\(key) must be one of: \(allowed).")
    }

    /// A stored enum by its raw value or its display name.
    public func choice<Option: CaseIterable & RawRepresentable>(
        _ key: String, _ type: Option.Type, displayName: (Option) -> String
    ) throws -> Option? where Option.RawValue == String {
        try choice(key, Array(type.allCases)) { [$0.rawValue, displayName($0)] }
    }

    nonisolated static func folded(_ text: String) -> String {
        text.lowercased().filter { !" _-".contains($0) }
    }

    /// A due date with an optional time ("2026-12-01" or "2026-12-01 09:30"): missing gives
    /// `nil`, empty gives `.some(nil)` (clear it). A date alone is due at
    /// `DueDateParser.defaultHour`, like a date typed in the app.
    public func optionalDueDate(_ key: String, calendar: Calendar = .current) throws -> Date?? {
        guard let text = text(key) else { return nil }
        if text.isEmpty { return .some(nil) }
        let pieces = text.replacingOccurrences(of: "T", with: " ").split(separator: " ")
        let day = pieces.first.map { $0.split(separator: "-").compactMap { Int($0) } } ?? []
        let time = pieces.count > 1 ? pieces[1].split(separator: ":").compactMap { Int($0) } : [DueDateParser.defaultHour, 0]
        guard pieces.count <= 2, day.count == 3, time.count == 2, (0...23).contains(time[0]), (0...59).contains(time[1]),
              let date = calendar.date(from: DateComponents(year: day[0], month: day[1], day: day[2],
                                                            hour: time[0], minute: time[1])),
              calendar.component(.day, from: date) == day[2] else {
            throw ConnectorToolError.failed("\(key) must look like 2026-12-01 or 2026-12-01 09:30.")
        }
        return .some(date)
    }
}
