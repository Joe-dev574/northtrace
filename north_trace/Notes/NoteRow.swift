//
//  NoteRow.swift
//  north_trace
//
//  Ported from Helix 1's NoteRowView.swift and NoteCardView.swift (Phase 5, file 68): one note
//  in a list, and its right-click menu. Changes from Helix:
//  - A plain list row in the Apple Notes manner (title; date and a line of the words; where
//    it's filed), drawn by the List so selection, focus and VoiceOver work as they do
//    elsewhere. Helix drew a card with its own background, gradients, a coloured spine, hover
//    scaling and glow, and hard-coded colours for each note type.
//  - The preview comes from the stored words (`NoteListing.preview`); Helix decoded every
//    note's RTF each time a row drew.
//  - Menu actions go through the model, each one named undo step: Pin, Duplicate (pictures
//    included), Move to Folder / Project, Change Type (refused once a note has content, as in
//    the inspector) and Move to Trash. Helix set properties directly, showed an alert before a
//    Trash move that Undo can reverse, and offered Delete Permanently (NorthTrace deletes only
//    through the Trash's 7-day purge).
//  - Dragging carries the note's `NavigationTarget` (the sidebar's drop type); Helix dragged its
//    id as plain text.
//  - Double-click opens the note in its own window (Phase 10d), like Open in New Window.
//  - Open in New Window works (file 69; Helix's item did nothing), and Share is the same menu
//    as the note screen's toolbar.
//  Dropped: Copy Link (Helix's `helix://` links; NorthTrace's open only inside the app for now).
//

import Core
import Design
import Editor
import SwiftData
import SwiftUI

struct NoteRow: View {
    let note: Note
    /// Whether to say which folder the note is in (in the all-notes list, not a folder's).
    let showsFolder: Bool
    let folders: [Folder]
    let projects: [Project]

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.openWindow) private var openWindow
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    var body: some View {
        // A row can redraw for its note after a purge removed it, before the list drops it.
        if note.isLive {
            row
                .draggable(NavigationTarget.note(note.id)) {
                    Label(displayTitle, systemImage: note.type.icon).padding(Spacing.sm)
                }
                .contextMenu { menu }
                // Double-click opens the note in its own window to read or write, as Helix
                // did; a single click still selects it (Phase 10d, Joseph 2026-11-29).
                .simultaneousGesture(TapGesture(count: 2).onEnded {
                    openWindow(id: SceneID.note, value: note.id)
                })
        }
    }

    private var displayTitle: String {
        note.title.isEmpty ? String(localized: "Untitled Note") : note.title
    }

    private var row: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let preview = NoteListing.preview(of: note)
        return VStack(alignment: .leading, spacing: Spacing.xs / 2) {
            HStack(spacing: Spacing.xs) {
                Text(displayTitle)
                    .font(.headline)
                    .foregroundStyle(note.title.isEmpty ? theme.secondaryText : theme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if note.isPinned {
                    Image(systemName: "pin.fill")
                        .imageScale(.small)
                        .foregroundStyle(.tint)
                        .accessibilityLabel(Text("Pinned"))
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(note.updatedAt, format: .dateTime.day().month(.abbreviated))
                    .monospacedDigit()
                    .foregroundStyle(theme.primaryText)
                Text(preview.isEmpty ? String(localized: "No additional text") : preview)
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(2)
            }
            .font(.subheadline)
            filedUnder(theme)
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    /// The note's type, and where it's filed: folder, project, tags and attachments.
    private func filedUnder(_ theme: WorkspaceTheme) -> some View {
        HStack(spacing: Spacing.sm) {
            Label(note.type.displayName, systemImage: note.type.icon)
            if showsFolder, let folder = note.folder {
                Label(folder.name, systemImage: "folder")
            }
            if let project = note.project {
                Label(project.title, systemImage: "square.stack.3d.up")
            }
            if !note.liveTags.isEmpty {
                Label(note.liveTags.map(\.name).formatted(.list(type: .and, width: .narrow)), systemImage: "tag")
            }
            if !note.liveAttachments.isEmpty {
                Label {
                    Text("\(note.liveAttachments.count) attachments")
                } icon: {
                    Image(systemName: "paperclip")
                }
            }
        }
        .labelStyle(.titleAndIcon)
        .font(.caption)
        .lineLimit(1)
        .foregroundStyle(theme.secondaryText)
    }

    // MARK: - Menu

    @ViewBuilder
    private var menu: some View {
        Button("Open in New Window", systemImage: "macwindow.badge.plus") {
            openWindow(id: SceneID.note, value: note.id)
        }
        Divider()
        Button(note.isPinned ? "Unpin" : "Pin", systemImage: note.isPinned ? "pin.slash" : "pin") {
            step(note.isPinned ? String(localized: "Unpin Note") : String(localized: "Pin Note")) {
                note.setPinned(!note.isPinned)
            }
        }
        Button("Duplicate", systemImage: "plus.square.on.square") {
            let copy = step(String(localized: "Duplicate Note")) { note.duplicateWithPictures(by: .thisMac) }
            try? context.save()
            router.show(.note(copy.id))
        }
        Divider()
        Menu("Move to Folder", systemImage: "folder") {
            Button("No Folder") { step(String(localized: "Move to Folder")) { note.file(in: nil) } }
            Divider()
            ForEach(folders) { folder in
                Button(folder.pathName) { step(String(localized: "Move to Folder")) { note.file(in: folder) } }
                    .disabled(note.folder === folder)
            }
        }
        Menu("Move to Project", systemImage: "square.stack.3d.up") {
            Button("No Project") { step(String(localized: "Move to Project")) { note.assign(to: nil) } }
            Divider()
            ForEach(projects) { project in
                Button(project.title) { step(String(localized: "Move to Project")) { note.assign(to: project) } }
                    .disabled(note.project === project)
            }
        }
        Menu("Change Type", systemImage: note.type.icon) {
            ForEach(NoteType.allCases) { type in
                Button(type.displayName, systemImage: type.icon) {
                    step(String(localized: "Change Note Type")) { note.changeType(to: type) }
                }
                .disabled(type == note.type || !note.canChangeType(to: type))
            }
        }
        Divider()
        Menu("Share", systemImage: "square.and.arrow.up") {
            NoteShareMenu(note: note)
        }
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) {
            if router.detail == .note(note.id) { router.show(nil) }
            step(String(localized: "Move to Trash")) { note.moveToTrash() }
        }
    }

    @discardableResult
    private func step<Result>(_ name: String, _ change: () -> Result) -> Result {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
