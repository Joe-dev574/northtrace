//
//  NoteAttachmentList.swift
//  north_trace
//
//  Ported from Helix 1's AttachmentShelfView, AttachmentCardView and AttachmentPreviewView
//  (Phase 5, file 70): a note's pictures and files, as a section of the note inspector.
//  Changes from Helix:
//  - Remove moves the file to the Trash, as one undo step (`Note.removeAttachment`). Helix
//    deleted it for good (`context.delete`) and left a picture's marker in the note's text.
//    A picture the text shows is taken out of the text instead (`NoteEditorController
//    .removePicture`, the editor's own undo step); the note's session then moves it to the
//    Trash when it saves, and Undo brings both back.
//  - Rows in the inspector's list, with a small thumbnail made once (`PictureCompression
//    .thumbnail`). Helix drew fixed 150 × 108 cards in a sideways-scrolling shelf, decoded each
//    full picture on every redraw, and showed the raw MIME type ("image/png").
//  - Opening shows the file in Quick Look from its own folder in the temporary directory.
//    Helix wrote every file to the same folder by name, so two "image.png" files overwrote
//    each other.
//  - Only live attachments are listed (`liveAttachments`).
//  Dropped: the shelf's collapse chevron (the inspector's sections do that job) and the white
//  "open" badge drawn over the thumbnail.
//

import Core
import Design
import Editor
import OSLog
import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct NoteAttachmentsSection: View {
    let note: Note
    /// The note's editor, which takes a picture out of the text; `nil` where none is showing.
    let controller: NoteEditorController?
    let theme: WorkspaceTheme

    @Environment(\.modelContext) private var context
    @State private var previewURL: URL?

    var body: some View {
        let attachments = note.liveAttachments
        // Shown only when there are some: files arrive through Attach in the toolbar.
        if !attachments.isEmpty {
            Section {
                ForEach(attachments) { attachment in
                    NoteAttachmentRow(attachment: attachment, theme: theme,
                                      open: { open(attachment) }, remove: { remove(attachment) })
                }
            } header: {
                InspectorHeader(title: String(localized: "Attachments"), count: attachments.count)
            }
            .quickLookPreview($previewURL)
        }
    }

    /// Writes the file into a folder of its own in the temporary directory and shows it in
    /// Quick Look.
    private func open(_ attachment: NoteAttachment) {
        let folder = URL.temporaryDirectory.appending(path: attachment.id.uuidString, directoryHint: .isDirectory)
        let name = attachment.filename.isEmpty ? String(localized: "Attachment") : attachment.filename
        let url = folder.appending(path: name.replacingOccurrences(of: "/", with: "-"))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try attachment.data.write(to: url)
            previewURL = url
        } catch {
            AppLog.noteEditor.error("Couldn't write an attachment for Quick Look: \(error.localizedDescription)")
        }
    }

    private func remove(_ attachment: NoteAttachment) {
        // A picture in the text leaves through the editor, so the text and the file agree.
        if attachment.isImage, !note.type.isMarkdown, controller?.removePicture(attachment.id) == true { return }
        UndoStep.perform(String(localized: "Remove Attachment"), undoManager: context.undoManager) {
            note.removeAttachment(attachment)
        }
    }
}

/// One picture or file: a thumbnail or icon, its name, kind and size.
private struct NoteAttachmentRow: View {
    let attachment: NoteAttachment
    let theme: WorkspaceTheme
    let open: () -> Void
    let remove: () -> Void

    @ScaledMetric(relativeTo: .body) private var thumbnailSize = 40
    @Environment(\.displayScale) private var displayScale
    @State private var thumbnail: CGImage?

    var body: some View {
        Button(action: open) {
            HStack(spacing: Spacing.sm) {
                preview
                    .frame(width: thumbnailSize, height: thumbnailSize)
                    .clipShape(.rect(cornerRadius: Radius.chip / 2))
                VStack(alignment: .leading, spacing: 2) {
                    Text(attachment.filename.isEmpty ? String(localized: "Attachment") : attachment.filename)
                        .font(.callout)
                        .foregroundStyle(theme.primaryText)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Text("\(kind) · \(attachment.data.count.formatted(.byteCount(style: .file)))")
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Open in Quick Look")
        .accessibilityHint(Text("Opens in Quick Look"))
        .contextMenu {
            Button("Open in Quick Look", systemImage: "eye", action: open)
            Divider()
            Button("Remove", systemImage: "trash", role: .destructive, action: remove)
        }
        .task(id: attachment.id) {
            guard attachment.isImage else { return }
            thumbnail = PictureCompression.thumbnail(of: attachment.data,
                                                     maxPixelSize: Int((thumbnailSize * displayScale).rounded(.up)))
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let thumbnail {
            Image(decorative: thumbnail, scale: displayScale)
                .resizable()
                .scaledToFill()
        } else {
            Image(systemName: iconName)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.surfaceColor(.elevated))
        }
    }

    /// "PNG image", "PDF document"…, in the person's language; Helix showed the MIME type.
    private var kind: String {
        UTType(mimeType: attachment.mimeType)?.localizedDescription ?? String(localized: "File")
    }

    private var iconName: String {
        if attachment.isImage { return "photo" }
        if attachment.isPDF { return "doc.richtext" }
        if attachment.mimeType.hasPrefix("audio/") { return "waveform" }
        if attachment.mimeType.hasPrefix("video/") { return "film" }
        return "doc"
    }
}
