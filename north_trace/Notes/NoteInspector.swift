//
//  NoteInspector.swift
//  north_trace
//
//  Ported from Helix 1's NoteInspectorView.swift (Phase 5, file 66; split): the note's
//  slide-over inspector. This file holds the note's details (type, project, folder, tags);
//  NoteInspector+Sections.swift holds what's linked to it (tasks, plans, backlinks).
//  Changes from Helix:
//  - Every change goes through the note's own functions (`changeType`, `assign`, `file`,
//    tags through `TagPicker`), each one named undo step. Helix bound its pickers straight to
//    the note's properties and set `updatedAt` by hand in four `.onChange` handlers.
//  - The Type picker greys out a type that would change the note's format once it has
//    anything in it (`canChangeType`). Helix's note screen converted the body when the type
//    changed, losing the formatting and pictures going to Markdown.
//  - Folders come from `Folder.choices`: a note outside any project can be filed too, and
//    nested folders show their path.
//  - The screen passes the note only; the inspector queries what it lists. Helix took eleven
//    inputs, among them every note, task and folder in the store.
//  Dropped: today's calendar events (Calendar is after the first release) and the checklist
//  panel (on the "Later" list). Reminders' "Sync to Reminders" menu joins with Phase 6. The
//  attachments section is NoteAttachmentList.swift (file 70).
//

import Core
import Design
import Editor
import SwiftData
import SwiftUI

struct NoteInspector: View {
    let note: Note
    /// The note's editor, for taking a picture out of the text; `nil` where none is showing.
    var controller: NoteEditorController?

    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]
    @Query(filter: #Predicate<Folder> { $0.deletedAt == nil })
    private var folders: [Folder]

    private var theme: WorkspaceTheme { WorkspaceTheme(storedValue: storedTheme) }

    var body: some View {
        Form {
            detailsSection
            tagsSection
            NoteAttachmentsSection(note: note, controller: controller, theme: theme)
            NoteTasksSection(note: note, theme: theme)
            NoteLinkedPlansSection(note: note, theme: theme)
            NoteBacklinksSection(noteID: note.id, theme: theme)
                .id(note.id)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .workspaceSurface(.elevated)
    }

    // MARK: - Details

    private var detailsSection: some View {
        Section {
            Picker("Type", selection: Binding(get: { note.type }, set: { newType in
                step(String(localized: "Change Note Type")) { note.changeType(to: newType) }
            })) {
                ForEach(NoteType.allCases) { type in
                    Label {
                        Text(type.displayName)
                        Text(type.formatHint)
                    } icon: {
                        Image(systemName: type.icon)
                    }
                    .tag(type)
                    .disabled(!note.canChangeType(to: type))
                }
            }

            Picker("Project", selection: Binding(get: { note.project }, set: { project in
                step(String(localized: "Move to Project")) { note.assign(to: project) }
            })) {
                Text("None").tag(Project?.none)
                ForEach(projectChoices) { project in
                    Text(project.title).tag(Project?.some(project))
                }
            }

            Picker("Folder", selection: Binding(get: { note.folder }, set: { folder in
                step(String(localized: "Move to Folder")) { note.file(in: folder) }
            })) {
                Text("None").tag(Folder?.none)
                ForEach(Folder.choices(forNoteIn: note.project, current: note.folder, among: folders)) { folder in
                    Text(folder.pathName).tag(Folder?.some(folder))
                }
            }
        } header: {
            InspectorHeader(title: String(localized: "Details"))
        } footer: {
            typeFooter
        }
    }

    /// Says why some types are greyed out, so a disabled choice isn't a mystery.
    @ViewBuilder
    private var typeFooter: some View {
        if note.isDailyNote {
            Text("Daily notes are always Notes.")
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
        } else if NoteType.allCases.contains(where: { !note.canChangeType(to: $0) }) {
            Text("A note with writing in it keeps its format: rich text or Markdown.")
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
        }
    }

    /// The live, unarchived projects, plus the note's own if it's archived, so the picker
    /// always shows its value.
    private var projectChoices: [Project] {
        guard let current = note.project, !projects.contains(where: { $0 === current }) else { return projects }
        return projects + [current]
    }

    // MARK: - Tags

    private var tagsSection: some View {
        Section {
            if note.liveTags.isEmpty {
                Text("No tags yet. Tags gather notes and tasks on one subject, wherever they're filed.")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
            } else {
                TagChips(tags: note.liveTags)
            }
            TagPicker(item: note)
        } header: {
            InspectorHeader(title: String(localized: "Tags"), count: note.liveTags.count)
        }
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}

/// An inspector section's title, with how many items it holds.
struct InspectorHeader<Accessory: View>: View {
    let title: String
    var count: Int?
    @ViewBuilder var accessory: () -> Accessory

    init(title: String, count: Int? = nil, @ViewBuilder accessory: @escaping () -> Accessory = { EmptyView() }) {
        self.title = title
        self.count = count
        self.accessory = accessory
    }

    var body: some View {
        HStack(spacing: Spacing.sm) {
            // Read as one element ("Tasks, 3"); the accessory stays its own button.
            HStack(spacing: Spacing.sm) {
                Text(title).sectionLabelStyle()
                if let count, count > 0 {
                    Text(count, format: .number)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.tint)
                        .padding(.horizontal, Spacing.sm)
                        .background(.tint.opacity(0.15), in: Capsule())
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer()
            accessory()
        }
    }
}
