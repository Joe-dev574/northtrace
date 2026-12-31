//
//  TaskPriority.swift
//  Core
//
//  New in NorthTrace, from Helix 1's `UserTask.priority: Int` (Phase 2, file 15).
//  Helix used bare numbers 1–4, and its model defaulted to 2 (High) while both task screens
//  defaulted to 4 (Low), so tasks from sync, the connector or capture came out High.
//

import Foundation

/// How urgent a task is. Stored as its number so lists can sort by it (most urgent first).
public nonisolated enum TaskPriority: Int, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored and match Helix 1's numbers (so the importer copies them
    // unchanged). Never renumber them; TaskPriorityTests locks them.
    case urgent = 1
    case high = 2
    case medium = 3
    case low = 4

    /// The one default, matching what Helix's task screens used.
    public static let defaultPriority = TaskPriority.low

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .urgent: String(localized: "Urgent 🚨", bundle: .module)
        case .high:   String(localized: "High ‼️", bundle: .module)
        case .medium: String(localized: "Medium❗️", bundle: .module)
        case .low:    String(localized: "Low ⚠️", bundle: .module)
        }
    }

    /// The priority for a stored number, clamped into range (so bad data still reads sensibly).
    public init(storedValue: Int) {
        self = TaskPriority(rawValue: min(max(storedValue, 1), 4)) ?? .defaultPriority
    }
}
