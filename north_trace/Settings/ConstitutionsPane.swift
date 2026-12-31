//
//  ConstitutionsPane.swift
//  north_trace
//
//  Ported from Helix 1's Views/Settings/ProjectProfileEditor.swift (Phase 10, file 107):
//  Settings ▸ Constitutions, where the rules coding agents follow are written: one
//  Constitution per stack, one of them Shared. The four sections are plain text the connector
//  hands to Claude (`get_constitution`). Changes from Helix:
//  - A list of Constitutions beside the editor, instead of a menu picker over the fields.
//  - Every edit goes through Core (`rename`, `setText(_:of:)`, `Constitution.markShared`,
//    `makeNew`), so each is stamped and Shared stays single across sync. Helix bound the
//    fields and fixed Shared up after the fact.
//  - The Default is the seed row found by its fixed id (`isDefault`), so it can be renamed;
//    Helix found it by the name "Default", so renaming it broke the fallback, and it
//    refused renames for that reason. It still can't go to the Trash.
//  - Move to Trash, undoable, with the plans that followed it falling back to the Default
//    (`Constitution.applying`). Helix deleted for good.
//  - Names are unique among live Constitutions, any case (`isNameTaken`), checked as you type.
//  - Dropped: Helix's "Slice 2" notes and the persisted selection; the "coming soon" plan
//    picker exists (a plan's Plan Tree section, file 91).
//

import Core
import Design
import SwiftData
import SwiftUI

struct ConstitutionsPane: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Constitution> { $0.deletedAt == nil }, sort: \Constitution.name)
    private var constitutions: [Constitution]
    @State private var selectedID: UUID?
    @State private var showsNew = false
    @State private var showsHelp = false
    @State private var trashing: Constitution?

    /// The Default first, then the others by name.
    private var ordered: [Constitution] {
        constitutions.filter(\.isDefault) + constitutions.filter { !$0.isDefault }
    }

    private var selected: Constitution? {
        ordered.first { $0.id == selectedID } ?? ordered.first
    }

    var body: some View {
        HStack(spacing: 0) {
            list
                .frame(width: 190)
            Divider()
            if let selected {
                ConstitutionEditor(constitution: selected, all: constitutions, showsHelp: $showsHelp)
                    .id(selected.id)
            } else {
                ContentUnavailableView("No Constitutions", systemImage: "scroll",
                                       description: Text("Click + to write the rules a coding agent follows for one stack."))
            }
        }
        .task {
            // The Default is made at launch; this only covers a store opened before it existed.
            _ = try? Constitution.ensureDefault(in: context)
        }
        .sheet(isPresented: $showsNew) {
            NewConstitutionSheet(all: constitutions) { made in selectedID = made.id }
        }
        .sheet(isPresented: $showsHelp) { ConstitutionHelpSheet() }
        .confirmationDialog(Text("Move “\(trashing?.name ?? "")” to the Trash?"),
                            isPresented: Binding(get: { trashing != nil }, set: { if !$0 { trashing = nil } }),
                            titleVisibility: .visible, presenting: trashing) { constitution in
            Button("Move to Trash", role: .destructive) {
                UndoStep.perform(String(localized: "Move to Trash"), undoManager: context.undoManager) {
                    if constitution.isShared { Constitution.markShared(nil, among: constitutions) }
                    constitution.moveToTrash()
                }
                if selectedID == constitution.id { selectedID = nil }
                trashing = nil
            }
            Button("Cancel", role: .cancel) { trashing = nil }
        } message: { _ in
            Text("Plans that follow it will follow the Default instead. You can undo this, or restore it from the Trash for \(TrashSchedule.retentionDays) days.")
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            List(selection: Binding(get: { selected?.id }, set: { selectedID = $0 })) {
                ForEach(ordered) { constitution in
                    ConstitutionRow(constitution: constitution).tag(constitution.id)
                        .themedSelection(isSelected: selected?.id == constitution.id)
                }
            }
            .listStyle(.sidebar)
            Divider()
            HStack(spacing: Spacing.sm) {
                Button("New Constitution", systemImage: "plus") { showsNew = true }
                    .help("New Constitution")
                Button("Move to Trash", systemImage: "minus") { trashing = selected }
                    .disabled(selected == nil || selected?.isDefault == true)
                    .help(selected?.isDefault == true ? "The Default can't go to the Trash" : "Move to Trash")
                Spacer()
                Button("About Constitutions", systemImage: "questionmark.circle") { showsHelp = true }
                    .help("What a Constitution is, and how to write one")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .padding(Spacing.sm)
        }
    }
}

/// One Constitution in the list: its name, and whether it's the Default or Shared.
private struct ConstitutionRow: View {
    let constitution: Constitution

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(constitution.name.isEmpty ? String(localized: "Untitled") : constitution.name)
                    .lineLimit(1)
                if constitution.isDefault || constitution.isShared {
                    Text(constitution.isShared ? String(localized: "Shared") : String(localized: "Default"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } icon: {
            Image(systemName: constitution.isShared ? "star.fill" : constitution.iconName ?? "scroll")
                .foregroundStyle(constitution.isShared ? Color.attention : Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The selected Constitution: its name, Shared, and the four sections.
private struct ConstitutionEditor: View {
    let constitution: Constitution
    let all: [Constitution]
    @Binding var showsHelp: Bool

    @Environment(\.modelContext) private var context
    @State private var name = ""

    var body: some View {
        let nameTaken = Constitution.isNameTaken(name, among: all, excluding: constitution)
        Form {
            Section {
                TextField("Name", text: $name, prompt: Text("For example, Swift and SwiftUI"))
                    .onSubmit { commitName(taken: nameTaken) }
                    .onChange(of: name) { commitName(taken: Constitution.isNameTaken(name, among: all, excluding: constitution)) }
                if nameTaken {
                    Label("Another Constitution already has this name.", systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.attention)
                }
                Toggle(isOn: Binding(get: { constitution.isShared }, set: { on in
                    UndoStep.perform(on ? String(localized: "Make Shared") : String(localized: "Stop Sharing"),
                                     undoManager: context.undoManager) {
                        Constitution.markShared(on ? constitution : nil, among: all)
                    }
                })) {
                    Text("Shared")
                    Text("Applies to every plan, read before the plan's own Constitution or the Default.")
                }
            } footer: {
                Text(constitution.isDefault
                     ? "The Default applies to plans that don't pick a Constitution."
                     : "A plan picks it under Plan Tree on its page.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            section(.techStack, title: "Tech Stack", hint: "Swift 6 and SwiftUI, SwiftData, macOS and iOS 26",
                    footer: "Language, frameworks, platforms and build tools.")
            section(.conventions, title: "Conventions", hint: "PascalCase types, 4-space indent, async/await instead of Combine",
                    footer: "How code is written here.")
            section(.preferredPatterns, title: "Preferred Patterns", hint: "@Query and @Bindable, one file per view, pure rules in a package",
                    footer: "The architecture to reach for.")
            section(.constraints, title: "Constraints", hint: "No third-party dependencies, no force unwraps, no print()",
                    footer: "Hard rules that are never broken.")
        }
        .formStyle(.grouped)
        .onAppear { name = constitution.name }
    }

    private func commitName(taken: Bool) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !taken else { return }
        constitution.rename(to: trimmed)
    }

    private func section(_ part: Constitution.Section, title: LocalizedStringKey, hint: String,
                         footer: LocalizedStringKey) -> some View {
        Section {
            TextField(title, text: Binding(get: { constitution.text(of: part) },
                                           set: { constitution.setText($0, of: part) }),
                      prompt: Text(hint), axis: .vertical)
                .lineLimit(3...12)
                .labelsHidden()
        } header: {
            Text(title)
        } footer: {
            Text(footer).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Name a new Constitution; nothing is made until Create.
private struct NewConstitutionSheet: View {
    let all: [Constitution]
    let created: (Constitution) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let taken = Constitution.isNameTaken(trimmed, among: all)
        Form {
            Section {
                TextField("Name", text: $name, prompt: Text("For example, Rust and tokio"))
                    .focused($focused)
                    .onSubmit { create(trimmed, taken: taken) }
                if taken {
                    Label("Another Constitution already has this name.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.attention)
                }
            } header: {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text("New Constitution").font(.headline)
                    Text("One for each stack you work in.").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create") { create(trimmed, taken: taken) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty || taken)
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 380)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { focused = true }
    }

    private func create(_ trimmed: String, taken: Bool) {
        guard !trimmed.isEmpty, !taken else { return }
        let made = UndoStep.perform(String(localized: "New Constitution"), undoManager: context.undoManager) {
            Constitution.makeNew(named: trimmed, context: context)
        }
        guard let made else { return }
        try? context.save()
        created(made)
        dismiss()
    }
}
