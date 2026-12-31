//
//  WriteTools+Constitutions.swift
//  Connector
//
//  The write tools for Constitutions (Phase 9, file 103), from the project-profile tools in
//  Helix 1's HelixConnectorDevTools.swift. See WriteTools.swift for the rules. Changes from
//  Helix besides those: edits go through Core's Constitution functions (Helix set the fields
//  directly), names are unique among Constitutions outside the Trash, and the Shared
//  Constitution can be set or cleared.
//

import Core
import Foundation
import SwiftData

extension NorthTraceToolbox {

    private static let constitutionKeys: [(key: String, section: Constitution.Section)] = [
        ("tech_stack", .techStack), ("conventions", .conventions),
        ("preferred_patterns", .preferredPatterns), ("constraints", .constraints),
    ]

    static var constitutionWriteDefinitions: [[String: Any]] {
        let constitution: [String: Any] = [
            "tech_stack": text("Languages, frameworks, platforms, build tools."),
            "conventions": text("Coding conventions."), "preferred_patterns": text("Architecture and patterns to prefer."),
            "constraints": text("Hard rules that must never be broken."), "icon": text("SF Symbol name; empty clears it."),
            "shared": flag("Make this the Shared Constitution, which applies to every plan (false stops sharing it)."),
        ]
        return [
            write("create_constitution", "Create Constitution",
                  "Creates a Constitution: the tech stack, conventions, preferred patterns and constraints to follow. Attach it to plans with update_build_plan(constitution_id:).",
                  properties: constitution.merging(["name": text("Name, usually the project's.")]) { $1 }, required: ["name"]),
            write("update_constitution", "Update Constitution",
                  "Replaces the sections you pass; the rest stay. Read it first with get_constitution.",
                  properties: constitution.merging(["id": text("Constitution id."), "name": text("New name.")]) { $1 },
                  required: ["id"]),
        ]
    }

    func callConstitutionWrite(_ name: String, _ args: ConnectorArguments) throws -> String? {
        switch name {
        case "create_constitution": try createConstitution(args)
        case "update_constitution": try updateConstitution(args)
        default: nil
        }
    }

    // MARK: - Constitutions

    private func createConstitution(_ args: ConnectorArguments) throws -> String {
        let name = try args.requiredString("name")
        let all = (try? context.fetch(FetchDescriptor<Constitution>())) ?? []
        guard !Constitution.isNameTaken(name, among: all) else {
            throw ConnectorToolError.failed("A Constitution named “\(name)” already exists; use update_constitution.")
        }
        return try change("Create Constitution") {
            guard let constitution = Constitution.makeNew(named: name, context: context) else { return "" }
            edit(constitution, args, among: all + [constitution])
            return "Created Constitution “\(name)” (id: \(constitution.id))."
        }
    }

    private func updateConstitution(_ args: ConnectorArguments) throws -> String {
        let constitution = try writable(Constitution.self, id: args.requiredUUID("id"), label: "Constitution")
        let all = (try? context.fetch(FetchDescriptor<Constitution>())) ?? []
        let name = args.text("name")
        if let name {
            guard !name.isEmpty else { throw ConnectorToolError.failed("name can't be empty.") }
            guard !Constitution.isNameTaken(name, among: all, excluding: constitution) else {
                throw ConnectorToolError.failed("Another Constitution is already named “\(name)”.")
            }
        }
        return try change("Edit Constitution") {
            var changed = edit(constitution, args, among: all)
            if let name { constitution.rename(to: name, at: now()); changed.insert("name", at: 0) }
            return Self.updated(changed, on: constitution.name)
        }
    }

    /// Applies the section, icon and Shared arguments; returns what changed.
    @discardableResult
    private func edit(_ constitution: Constitution, _ args: ConnectorArguments, among all: [Constitution]) -> [String] {
        var changed: [String] = []
        for (key, section) in Self.constitutionKeys {
            if let value = args.text(key) { constitution.setText(value, of: section, at: now()); changed.append(key.replacingOccurrences(of: "_", with: " ")) }
        }
        if let icon = args.text("icon") { constitution.setIcon(icon, at: now()); changed.append("icon") }
        if let shared = args.optionalBool("shared") {
            if shared { Constitution.markShared(constitution, among: all) }
            else if constitution.isShared { Constitution.markShared(nil, among: all) }
            changed.append("Shared")
        }
        return changed
    }
}
