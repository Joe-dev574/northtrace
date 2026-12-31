//
//  NewReleaseSheet.swift
//  north_trace
//
//  Ported from NewReleaseSheet in Helix 1's Views/Dev/ReleasesView.swift (Phase 8, file 94):
//  pick the project and kind; the sheet suggests the next version and says how many checklist
//  items the kind adds. Changes from Helix:
//  - Made through `Release.makeNew` (Core) as one undo step, saved before the window keeps its
//    id; Helix built the release in the sheet.
//  - The suggestion ignores trashed releases (`Release.suggestedVersion`), and a version you
//    typed is kept when the project or kind changes, as in Helix.
//  - A grouped form that sizes itself, without Helix's header tile; the checklist count has
//    plural forms.
//

import Core
import Design
import SwiftData
import SwiftUI

struct NewReleaseSheet: View {
    /// The project picked at first, when the sheet opens from a project.
    var project: Project?
    let created: (Release) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]

    @State private var chosenProject: Project?
    @State private var kind = ReleaseKind.firstRelease
    @State private var version = ""
    @State private var buildNumber = "1"
    /// Set once the version is typed, so changing the project or kind doesn't replace it.
    @State private var versionEdited = false

    private var canCreate: Bool { !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Form {
            Section {
                Picker("Project", selection: $chosenProject) {
                    Text("No Project").tag(Project?.none)
                    ForEach(projects) { Text($0.title).tag(Project?.some($0)) }
                }
                Picker("Kind", selection: $kind) {
                    ForEach(ReleaseKind.allCases) { kind in
                        Label(kind.displayName, systemImage: kind.systemImage).tag(kind)
                    }
                }
                TextField("Version", text: Binding(get: { version }, set: { version = $0; versionEdited = true }),
                          prompt: Text(verbatim: "1.0"))
                    .monospacedDigit()
                TextField("Build", text: $buildNumber, prompt: Text(verbatim: "1"))
                    .monospacedDigit()
            } header: {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text("New Release").font(.headline)
                    Text("One App Store version of a project.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Adds \(ReleaseChecklistTemplate.titles(for: kind).count) checklist items for this kind of release.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create Release", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            chosenProject = project
            suggest(resettingKind: true)
        }
        .onChange(of: chosenProject) { suggest(resettingKind: true) }
        .onChange(of: kind) { suggest(resettingKind: false) }
    }

    /// An Update once the project has a release; the next version unless one was typed.
    private func suggest(resettingKind: Bool) {
        if resettingKind {
            let hasReleases = (chosenProject?.releases ?? []).contains { !$0.isInTrash }
            kind = hasReleases ? .update : .firstRelease
        }
        guard !versionEdited else { return }
        version = Release.suggestedVersion(in: chosenProject, kind: kind)
    }

    private func create() {
        guard canCreate else { return }
        let release = UndoStep.perform(String(localized: "New Release"), undoManager: context.undoManager) {
            Release.makeNew(version: version, buildNumber: buildNumber, kind: kind, project: chosenProject, context: context)
        }
        guard let release else { return }
        // Saved first, so the release's identity is final before the window keeps it.
        try? context.save()
        created(release)
        dismiss()
    }
}
