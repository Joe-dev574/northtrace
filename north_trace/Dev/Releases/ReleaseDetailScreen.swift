//
//  ReleaseDetailScreen.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/ReleaseDetailView.swift (Phase 8, file 94; 629 lines), split
//  into this screen (header, plans, What's New, internal notes, issues), ReleaseChecklistSection
//  and ReleaseReviewSection. Changes from Helix:
//  - Every edit goes through the model (Core's Release+Editing), each stamped, and the menus
//    are named undo steps. Helix bound the fields and stamped the release from `onChange`.
//  - A grouped form like the other Dev screens. The toolbar is fixed: one Release menu with
//    Copy Release Notes (with or without the internal notes) and Move to Trash, which is
//    undoable; Helix deleted for good after a confirmation (Dev deletion is file 96).
//  - Draft from Plans asks before replacing text you wrote, as in Helix, and uses live plans.
//  - The Add Plan menu lists live plans past the Idea stage in no other release, this
//    release's project first (`attachablePlans`); Helix listed trashed plans too.
//  - The What's New count turns the danger colour past Apple's limit and says so in words.
//  The Dev help button returned with the in-app help (file 110): `HelpButton` opens the Dev page.
//

import AppKit
import Core
import Design
import SwiftData
import SwiftUI

struct ReleaseDetailScreen: View {
    let release: Release

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var confirmsDraft = false
    @State private var trashing: DevTrashRequest?

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }, sort: \BuildPlan.updatedAt, order: .reverse)
    private var plans: [BuildPlan]

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        Form {
            header(theme)
            plansSection(theme)
            Section {
                TextField("What's New", text: Binding(get: { release.whatsNew }, set: { release.setWhatsNew($0) }),
                          prompt: Text("What changed for people using the app, in their words"), axis: .vertical)
                    .lineLimit(4...16)
            } header: {
                HStack {
                    Text("What's New")
                    Text("Public, shown on the App Store").foregroundStyle(theme.secondaryText)
                    Spacer()
                    Button("Draft from Plans", systemImage: "wand.and.stars") {
                        if release.whatsNew.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { draft() } else { confirmsDraft = true }
                    }
                    .buttonStyle(.borderless)
                    .disabled(release.livePlans.isEmpty)
                    .help(release.livePlans.isEmpty ? "Add build plans first" : "Write a line for each plan in this release")
                }
            } footer: {
                let over = WhatsNewDraft.isOverLimit(release.whatsNew)
                Text("\(release.whatsNew.count) of \(WhatsNewDraft.characterLimit) characters\(over ? String(localized: ", over the App Store's limit") : "")")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(over ? Color.danger : theme.secondaryTextColor)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Section {
                TextField("Internal Notes", text: Binding(get: { release.internalNotes }, set: { release.setInternalNotes($0) }),
                          prompt: Text("What changed under the hood, migration notes, things to watch"), axis: .vertical)
                    .lineLimit(3...12)
            } header: {
                HStack {
                    Text("Internal Notes")
                    Text("Private, never published").foregroundStyle(theme.secondaryText)
                }
            }
            ReleaseChecklistSection(release: release, theme: theme)
            ReleaseReviewSection(release: release, theme: theme)
            issuesSection(theme)
        }
        .formStyle(.grouped)
        .devTrashConfirmation($trashing)
        .scrollContentBackground(.hidden)
        .navigationTitle(release.displayTitle)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Copy Release Notes", systemImage: "doc.on.doc") {
                        copy(release.releaseNotesMarkdown(includeInternalNotes: false))
                    }
                    Button("Copy Release Notes with Internal Notes", systemImage: "doc.on.doc.fill") {
                        copy(release.releaseNotesMarkdown(includeInternalNotes: true))
                    }
                    Divider()
                    Button("Move to Trash…", systemImage: "trash", role: .destructive) {
                        trashing = DevTrashRequest(release)
                    }
                } label: {
                    Label("Release", systemImage: "ellipsis.circle")
                }
                .help("Copy the release notes, or move the release to the Trash")
            }
            ToolbarItem { HelpButton(topic: "dev") }
        }
        .confirmationDialog("Replace What's New?", isPresented: $confirmsDraft, titleVisibility: .visible) {
            Button("Replace with Plan Titles", role: .destructive, action: draft)
        } message: {
            Text("Your text is replaced with a line for each build plan in this release. Undo brings it back.")
        }
    }

    // MARK: - Header

    private func header(_ theme: WorkspaceTheme) -> some View {
        Section {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                TextField("Version", text: Binding(get: { release.version }, set: { release.setVersion($0) }), prompt: Text(verbatim: "1.0"))
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .textFieldStyle(.plain)
                    .fixedSize()
                TextField("Build", text: Binding(get: { release.buildNumber }, set: { release.setBuildNumber($0) }), prompt: Text(verbatim: "1"))
                    .monospacedDigit()
                    .frame(maxWidth: 140)
                Spacer()
            }
            HStack(spacing: Spacing.md) {
                stageMenu(theme)
                Picker("Kind", selection: Binding(get: { release.kind }, set: { kind in
                    step(String(localized: "Change Kind")) { release.setKind(kind) }
                })) {
                    ForEach(ReleaseKind.allCases) { Label($0.displayName, systemImage: $0.systemImage).tag($0) }
                }
                .fixedSize()
                Picker("Project", selection: Binding(get: { release.project }, set: { project in
                    step(String(localized: "Move to Project")) { release.assign(to: project) }
                })) {
                    Text("No Project").tag(Project?.none)
                    ForEach(projects) { Text($0.title).tag(Project?.some($0)) }
                }
                .fixedSize()
                Spacer()
            }
            if let released = release.releasedAt {
                Label("Released \(released, format: .dateTime.day().month(.abbreviated).year())", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(theme.tint)
            } else {
                Toggle("Target Date", isOn: Binding(get: { release.targetDate != nil }, set: { on in
                    step(String(localized: "Change Target Date")) {
                        release.setTargetDate(on ? Calendar.current.date(byAdding: .day, value: 14, to: .now) : nil)
                    }
                }))
                if let target = release.targetDate {
                    DatePicker("Release By", selection: Binding(get: { target }, set: { release.setTargetDate($0) }),
                               displayedComponents: .date)
                }
            }
        }
    }

    /// The stage while preparing, and Mark Released / Not Released.
    private func stageMenu(_ theme: WorkspaceTheme) -> some View {
        Menu {
            if release.releasedAt == nil {
                Picker("Stage", selection: Binding(get: { release.stage }, set: { stage in
                    step(String(localized: "Change Stage")) { release.setStage(stage) }
                })) {
                    ForEach(ReleaseStage.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.inline)
                Divider()
                Button("Mark Released", systemImage: "checkmark.seal") {
                    step(String(localized: "Mark Released")) { release.markReleased() }
                }
            } else {
                Button("Mark Not Released", systemImage: "arrow.uturn.backward") {
                    step(String(localized: "Mark Not Released")) { release.markNotReleased() }
                }
            }
        } label: {
            StatusBadge(release.status.displayName, systemImage: release.status.systemImage, tint: release.status.tint(theme))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Change the release's stage, or mark it released")
    }

    // MARK: - Plans and issues

    private func plansSection(_ theme: WorkspaceTheme) -> some View {
        Section {
            ForEach(release.livePlans) { plan in
                HStack {
                    Button { router.open(.plan(plan.id)) } label: {
                        Label(plan.title.isEmpty ? String(localized: "Untitled Plan") : plan.title, systemImage: plan.status.systemImage)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    Text(plan.status.displayName)
                        .font(.caption)
                        .foregroundStyle(plan.status.tint(theme))
                    Button("Remove from Release", systemImage: "minus.circle") {
                        step(String(localized: "Remove Plan")) { release.exclude(plan) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Remove from this release")
                }
            }
            Menu("Add a Plan", systemImage: "plus.circle") {
                let candidates = release.attachablePlans(from: plans)
                if candidates.isEmpty { Text("No plans to add") }
                ForEach(candidates) { plan in
                    Button(plan.title.isEmpty ? String(localized: "Untitled Plan") : plan.title, systemImage: plan.status.systemImage) {
                        step(String(localized: "Add Plan")) { release.include(plan) }
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        } header: {
            Text("Build Plans in This Release")
        } footer: {
            if release.livePlans.isEmpty {
                Text("Add the build plans this version ships; their titles can draft the What's New text.")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
        }
    }

    private func issuesSection(_ theme: WorkspaceTheme) -> some View {
        Section {
            ForEach(release.liveIssues) { issue in
                Button { router.open(.issue(issue.id)) } label: {
                    HStack {
                        Label(issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title, systemImage: issue.severity.systemImage)
                        Spacer()
                        Text(issue.status.displayName)
                            .font(.caption)
                            .foregroundStyle(issue.status.tint(theme))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Issues")
        } footer: {
            if release.liveIssues.isEmpty {
                Text("Beta feedback and App Review rejections turned into issues show up here.")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
        }
    }

    // MARK: - Actions

    private func draft() {
        step(String(localized: "Draft What's New")) { release.draftWhatsNew() }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
