//
//  NoteEditorScreen.swift
//  north_trace
//
//  Ported from Helix 1's NoteEditorView.swift (Phase 5, file 67; split): a note's screen on
//  the Mac: its title, its body, a status bar, the toolbar and the slide-over inspector. The
//  body is NoteBodyEditor.swift; what the app hands the editor is NoteEditorSupport.swift.
//  Changes from Helix:
//  - One screen and one `NoteEditorSession` per note: the detail column gives the screen an
//    `.id` of the note's, so opening another note builds everything again. Helix reused its
//    view, swapped the model in `.onChange(of: note.id)`, and had to remember to save and
//    cancel timers that still pointed at the previous note.
//  - Changes from other devices are watched (`SyncResolver.EditBase`): the new version shows
//    quietly when nothing typed here is unsaved, otherwise the banner offers Show the New
//    Version / Keep Mine (decision 708A4429). Helix reloaded over the person's typing.
//  - The toolbar is fixed: the formatting items, Writer Mode, Share (file 69) and the
//    inspector. Helix added "N tasks found" and End of Day with state, which crashes AppKit.
//    Tasks found in the note (files 74 and 78) are offered in the status bar, in the content;
//    End of Day belonged to the dropped Update type.
//  - The title follows the first line until the person types one (Helix's `autoSyncTitle`
//    was never switched on). Titles change through `Note.rename(to:)`.
//  - The status bar's counts come from `NoteStats`, with plural forms in the String Catalog
//    (Helix showed "1 words"). A failed save shows a banner (Helix built an English alert).
//  Dropped: the legacy note-type migration, the type-change conversion and its comment-loss
//  alert (`Note.changeType` keeps a note's format once it has content), the view-tree walk
//  for the text view (`NoteEditorController` reaches the editor), the flush notifications,
//  the never-shown hard-delete dialog, today's calendar events, the JSON export, and the
//  picture size sheet (pictures fit the text's width; sizes may come back after the first
//  release).
//

import Core
import Design
import Editor
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct NoteEditorScreen: View {
    let note: Note

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @SceneStorage("noteInspectorShown") private var showsInspector = false
    @SceneStorage("noteWriterMode") private var writerMode = false
    @ScaledMetric(relativeTo: .body) private var readableWidth = 720

    @State private var session: NoteEditorSession
    @State private var controller = NoteEditorController()
    @State private var reloads = 0
    @State private var plainText = ""
    @State private var taskLines: [NoteTaskExtractor.Line] = []
    @State private var reviewsTasks = false
    @State private var isImporting = false
    @State private var importChoice = NoteAttachChoice.picture
    @State private var importFailed = false

    init(note: Note, context: ModelContext, device: DeviceIdentity) {
        self.note = note
        let shown = note.type.isMarkdown ? [] : Set(NoteBodyCodec.pictureIDs(in: NoteBodyCodec.decode(note.content)))
        let session = NoteEditorSession(note: note, context: context, device: device, shownPictures: shown)
        session.titleFollowsFirstLine = note.title.isEmpty
        _session = State(initialValue: session)
    }

    var body: some View {
        VStack(spacing: 0) {
            TitleField(String(localized: "Untitled Note"), text: Binding(get: { note.title }, set: { title in
                // Once the person types a title, it stops following the first line.
                session.titleFollowsFirstLine = false
                note.rename(to: title)
            }))
            .accessibilityLabel(Text("Note title"))
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(maxWidth: writerMode ? readableWidth : .infinity)
            Divider()
            NoteBodyEditor(note: note, session: session, controller: controller, reloads: reloads,
                           plainText: $plainText, taskLines: $taskLines)
                // A type change (only possible while the note is empty) brings the other editor.
                .id(note.type)
                .frame(maxWidth: writerMode ? readableWidth : .infinity, maxHeight: .infinity)
            NoteStatusBar(stats: NoteStats(plainText: plainText), writerMode: writerMode,
                          foundTasks: proposals.count) { reviewsTasks = true }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .workspaceSurface(.detail)
        .navigationTitle(note.title.isEmpty ? String(localized: "Untitled Note") : note.title)
        .safeAreaInset(edge: .top, spacing: 0) { banners }
        .toolbar { toolbar }
        .inspector(isPresented: $showsInspector) {
            NoteInspector(note: note, controller: controller)
                .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: importChoice == .picture ? [.image] : [.item]) { result in
            guard let url = try? result.get() else { return }
            // Markdown text can't hold a picture, so a Markdown note keeps it as an attachment.
            let choice = note.type.isMarkdown ? NoteAttachChoice.file : importChoice
            importFailed = !note.importFile(at: url, as: choice) { controller.insertPicture($0) }
        }
        .sheet(isPresented: $reviewsTasks) {
            NoteTaskReviewSheet(note: note, proposals: proposals)
        }
        .alert("The file couldn't be added", isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("NorthTrace couldn't read it. Check that the file is downloaded and try again.")
        }
        // Another device's edit arrived (sync merged it into the note).
        .onChange(of: SyncResolver.EditBase(note: note)) {
            if session.noteChangedElsewhere() == .showNewVersion { reloads += 1 }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { session.save() }
        }
        .onDisappear { session.save() }
        // File ▸ Print (⌘P) prints the note on screen.
        .focusedSceneValue(\.printableNote, note)
        // The Format menu's note items (Add Link…, Checklist, Add Comment…) reach the editor.
        .focusedSceneValue(\.noteEditor, controller)
    }

    /// Task-shaped lines in the draft not yet made into tasks from this note.
    private var proposals: [NoteTaskExtractor.Proposal] {
        note.taskProposals(in: taskLines)
    }

    // MARK: - Banners

    @ViewBuilder
    private var banners: some View {
        if let conflict = session.conflict {
            NoteBanner(systemImage: "arrow.triangle.2.circlepath", tint: .attention,
                       message: Text("This note changed on \(conflict.deviceName) while you were typing here.")) {
                Button("Show the New Version") {
                    session.showNewVersion()
                    reloads += 1
                }
                Button("Keep Mine") { session.keepMine() }
                    .help("Keeps your text here and saves the other version as a separate note.")
            }
        } else if session.saveFailed {
            NoteBanner(systemImage: "exclamationmark.triangle", tint: .attention,
                       message: Text("This note couldn't be saved. NorthTrace tries again as you keep typing.")) {
                EmptyView()
            }
        }
    }

    // MARK: - Toolbar

    /// The same items for every note and every state: toolbars are fixed per screen.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        NoteFormatToolbar(controller: controller) { choice in
            importChoice = choice
            isImporting = true
        }
        ToolbarItem(placement: .principal) {
            Toggle(isOn: $writerMode.animation(reduceMotion ? nil : .easeInOut(duration: 0.2))) {
                Label("Writer Mode", systemImage: "text.aligncenter")
            }
            .help("Writer Mode: a narrower column for distraction-free writing (⌘\\)")
            .keyboardShortcut("\\", modifiers: .command)
        }
        ToolbarItem {
            Menu {
                NoteShareMenu(note: note)
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .help("Copy, share or print this note")
        }
        ToolbarItem {
            Button { showsInspector.toggle() } label: {
                Label(showsInspector ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.trailing")
            }
            .help(showsInspector ? "Hide Inspector" : "Show Inspector")
            .keyboardShortcut("i", modifiers: [.command, .option])
        }
    }
}

// MARK: - Pieces

/// A message across the top of the note, with what the person can do about it.
private struct NoteBanner<Actions: View>: View {
    let systemImage: String
    let tint: Color
    let message: Text
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: systemImage).foregroundStyle(tint)
            message.font(.callout)
            Spacer()
            actions()
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .background(tint.opacity(0.12))
        .accessibilityElement(children: .contain)
    }
}

/// Words, characters and reading time along the bottom of the note, and the tasks found in it.
private struct NoteStatusBar: View {
    let stats: NoteStats
    let writerMode: Bool
    let foundTasks: Int
    let reviewTasks: () -> Void

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        HStack(spacing: Spacing.sm) {
            Text("\(stats.words) words")
            Text(verbatim: "·").accessibilityHidden(true)
            Text("\(stats.characters) characters")
            if stats.readingMinutes > 0 {
                Text(verbatim: "·").accessibilityHidden(true)
                Text("\(stats.readingMinutes) min read")
            }
            Spacer()
            if foundTasks > 0 {
                Button(action: reviewTasks) {
                    Label("\(foundTasks) tasks found", systemImage: "checklist")
                }
                .buttonStyle(.link)
                .help("Review the tasks found in this note (lines like “>tomorrow call Sam” and unticked checklist items) before making them")
            }
            if writerMode {
                Text("Writer Mode").fontWeight(.semibold)
            }
        }
        .font(.callout)
        .monospacedDigit()
        .foregroundStyle(theme.secondaryText)
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .workspaceSurface(.chrome)
        .accessibilityElement(children: .contain)
    }
}
