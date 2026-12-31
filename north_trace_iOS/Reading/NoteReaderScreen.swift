//
//  NoteReaderScreen.swift
//  north_trace_iOS
//
//  One note on iPhone and iPad, read-only (Phase 10c, new in NorthTrace; Helix Capture's
//  NoteBodyView and NoteReaderText were read for ideas). A Compose note is drawn by Editor's
//  shared renderer (`NoteBodyView`) with its pictures; a Markdown note by
//  `MarkdownNoteView`. Notes are written on the Mac; this screen has no editing at all. It
//  replaces the debug-only Notes (Debug) screen's reader.
//

import Core
import Design
import Editor
import SwiftUI

struct NoteReaderScreen: View {
    let note: Note

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                if !note.title.isEmpty {
                    Text(note.title)
                        .font(.title.bold())
                        .accessibilityAddTraits(.isHeader)
                }
                if let place = place {
                    Label(place, systemImage: "folder")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if note.type.isMarkdown {
                    MarkdownNoteView(markdown: note.content)
                } else {
                    NoteBodyView(text: NoteBodyCodec.decode(note.content), pictures: pictures)
                }
                Text("Edited \(note.updatedAt.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(Spacing.md)
            .frame(maxWidth: .infinity)
        }
        .textSelection(.enabled)
        .workspaceSurface(.canvas)
        .navigationTitle(note.title.isEmpty ? String(localized: "Note") : note.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// "Project ▸ Folder", or whichever of the two it has.
    private var place: String? {
        let parts = [note.project?.title, note.folder?.name].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ▸ ")
    }

    /// The phone only reads, so it never adds pictures.
    private var pictures: NotePictureSource {
        NotePictureSource(
            data: { id in note.liveAttachments.first { $0.id == id }?.data },
            add: { _, _ in nil })
    }
}
