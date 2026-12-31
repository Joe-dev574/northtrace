//
//  WriteTools.swift
//  Connector
//
//  The write tools' shared rules (Phase 9, file 103), ported from Helix 1's
//  Services/HelixConnectorDevTools.swift and HelixConnectorNoteTools.swift, split by area:
//  WriteTools+Plans (plans, phases, plan tasks), WriteTools+Constitutions, WriteTools+Issues
//  (issues and decisions), WriteTools+Releases (releases and App Review) and
//  WriteTools+Library (notes, tasks and the Trash). Every write:
//  - checks every argument first, then changes, so a bad argument never leaves half a change;
//  - goes through Core's own functions, the ones the screens use (stage and phase gates, the
//    hardening checklist, release checklists, a rejection becoming a High issue), which set
//    both sides of every link;
//  - is one undo step named "Grok: …" on the app's undo manager, so ⌘Z in NorthTrace undoes it;
//  - never deletes: moving to the Trash is the furthest it goes.
//  Changes from Helix:
//  - Tool names match the read tools and the app: plan tasks (Helix's dev tasks), Constitutions
//    (Helix's project profiles). Choices take the stored name or the name people see.
//  - Things in the Trash can't be changed until they're restored; Helix edited them.
//  - The app's own stage, phase and link functions do the checks; Helix repeated the stage
//    rules in the connector and set task ↔ project links on one side only.
//  - Phases (decision F46BF1A1), replacing and withdrawing decisions, unticking checklist items
//    and Trash for Dev items are new, because NorthTrace has them.
//

import Core
import Foundation
import SwiftData

extension NorthTraceToolbox {

    static var writeDefinitions: [[String: Any]] {
        planWriteDefinitions + constitutionWriteDefinitions + issueWriteDefinitions
            + releaseWriteDefinitions + libraryWriteDefinitions
    }

    /// Runs a write tool; `nil` when `name` isn't one.
    func callWrite(_ name: String, _ args: ConnectorArguments) throws -> String? {
        if let answer = try callPlanWrite(name, args) { return answer }
        if let answer = try callConstitutionWrite(name, args) { return answer }
        if let answer = try callIssueWrite(name, args) { return answer }
        if let answer = try callReleaseWrite(name, args) { return answer }
        return try callLibraryWrite(name, args)
    }

    // MARK: - Shared rules

    /// Runs `block` as one undo step named "Grok: `action`", then saves. `block` only
    /// changes: every check happens before it.
    func change<Result>(_ action: String, _ block: () -> Result) throws -> Result {
        let result = UndoStep.perform("Grok: \(action)", undoManager: context.undoManager, block)
        do {
            try context.save()
        } catch {
            throw ConnectorToolError.failed("NorthTrace couldn't save the change: \(error.localizedDescription)")
        }
        return result
    }

    /// The item with `id`, refused when it's in the Trash.
    func writable<T: PersistentModel & SyncedRecord>(_ type: T.Type, id: UUID, label: String) throws -> T {
        let item = try ConnectorFormat.find(type, id: id, in: context, label: label)
        guard !item.isInTrash else {
            throw ConnectorToolError.failed("That \(label) is in the Trash. Restore it in NorthTrace first.")
        }
        return item
    }

    /// `writable` for an optional id argument.
    func writable<T: PersistentModel & SyncedRecord>(_ type: T.Type, _ key: String, _ args: ConnectorArguments,
                                                     label: String) throws -> T? {
        try args.optionalUUID(key).map { try writable(type, id: $0, label: label) }
    }

    /// A link that may be cleared: missing gives `nil`, empty gives `.some(nil)`.
    func clearable<T: PersistentModel & SyncedRecord>(_ type: T.Type, _ key: String, _ args: ConnectorArguments,
                                                      label: String) throws -> T?? {
        guard let id = try args.clearableUUID(key) else { return nil }
        return .some(try id.map { try writable(type, id: $0, label: label) })
    }

    static func write(_ name: String, _ title: String, _ description: String,
                      properties: [String: Any], required: [String] = []) -> [String: Any] {
        tool(name, title, description, properties: properties, required: required, readOnly: false)
    }

    static func text(_ description: String) -> [String: Any] { ["type": "string", "description": description] }

    static func flag(_ description: String) -> [String: Any] { ["type": "boolean", "description": description] }

    static func ids(_ description: String) -> [String: Any] {
        ["type": "array", "items": ["type": "string"], "description": description]
    }

    static func oneOf(_ names: [String], _ description: String) -> [String: Any] {
        ["type": "string", "enum": names, "description": description]
    }

    /// "Updated A, B and C on “Title”." or "Nothing to change." for none.
    static func updated(_ changed: [String], on title: String) -> String {
        guard !changed.isEmpty else { return "Nothing to change: pass at least one field." }
        return "Updated \(changed.joined(separator: ", ")) on “\(ConnectorFormat.title(title))”."
    }
}
