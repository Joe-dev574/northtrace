//
//  CaptureScreen.swift
//  north_trace_iOS
//
//  Capture on iPhone and iPad (Phase 10b, file 113, from the Helix Capture app's CaptureView):
//  say what it is (Idea, Issue, Inspiration or Note), write it, add links and pictures, and
//  save. It waits in Capture on the Mac until it's sorted; the captures still waiting are
//  listed below, and tapping one edits it (`CaptureEditScreen`). Changes from Helix Capture:
//  - It saves a `Capture` record that syncs through iCloud with its pictures. Helix Capture
//    wrote a reminder to a Reminders list (asking for Reminders access first), with the kind and
//    photos as marker lines and the photos copied to iCloud Drive.
//  - No dictation or text recognition of its own: the keyboard's dictation and Live Text do
//    both without asking for the microphone or speech recognition.
//  - Photos and Camera sit in the Pictures section, always in view (a bottom toolbar is hidden
//    by the tab bar). The camera is offered only where there is one. Save is the toolbar's
//    checkmark, as in Helix Capture, and stays off until there's something to keep.
//  The quick-capture sheet, the share sheet and the widget come with file 113b.
//

import Core
import Design
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct CaptureScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @Query(filter: #Predicate<Capture> { $0.deletedAt == nil }) private var captures: [Capture]

    @State private var kind = CaptureKind.defaultKind
    @State private var text = ""
    @State private var links: [String] = []
    @State private var newLink = ""
    @State private var pictures: [CapturePictureStrip.Item] = []
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showsCamera = false
    @State private var savedCount = 0
    @FocusState private var writing: Bool

    private var theme: WorkspaceTheme { WorkspaceTheme(storedValue: storedTheme) }
    private var isEmpty: Bool { Capture.isEmpty(text: text, links: links, pictureCount: pictures.count) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Kind", selection: $kind) {
                        ForEach(CaptureKind.allCases) { kind in
                            Label(kind.displayName, systemImage: kind.systemImage).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    TextField("What's on your mind?", text: $text, axis: .vertical)
                        .lineLimit(3...12)
                        .focused($writing)
                }

                Section("Links") {
                    ForEach(links, id: \.self) { link in
                        Text(link).lineLimit(1).truncationMode(.middle)
                    }
                    .onDelete { links.remove(atOffsets: $0) }
                    HStack {
                        TextField("Add a link", text: $newLink)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit { addLink(newLink) }
                        PasteButton(payloadType: URL.self) { urls in
                            for url in urls { addLink(url.absoluteString) }
                        }
                        .labelStyle(.iconOnly)
                    }
                }

                Section("Pictures") {
                    if !pictures.isEmpty {
                        CapturePictureStrip(items: pictures) { id in pictures.removeAll { $0.id == id } }
                    }
                    CapturePictureButtons(photoItems: $photoItems, showsCamera: $showsCamera)
                }

                let waiting = Capture.waiting(captures)
                if !waiting.isEmpty {
                    Section {
                        ForEach(waiting) { capture in
                            NavigationLink {
                                CaptureEditScreen(capture: capture)
                            } label: {
                                Label(capture.titleLine.isEmpty ? capture.kind.displayName : capture.titleLine,
                                      systemImage: capture.kind.systemImage)
                                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                    // The icon shows the kind; VoiceOver says it too.
                                    .accessibilityLabel(capture.titleLine.isEmpty
                                        ? Text(capture.kind.displayName)
                                        : Text("\(capture.kind.displayName): \(capture.titleLine)"))
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { waiting[index].discard() }
                        }
                    } header: {
                        Text("Waiting on your Mac")
                    } footer: {
                        Text("Sort these in Capture on your Mac. Tap one to change it first.")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Capture")
            // Scrolling the form puts the keyboard away (Phase 11 check).
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark", action: save)
                        .disabled(isEmpty)
                }
            }
            .onChange(of: photoItems) { Task { await loadPhotos() } }
            .fullScreenCover(isPresented: $showsCamera) {
                CameraPicker { data in pictures.append(.init(id: UUID(), data: data)) }
                    .ignoresSafeArea()
            }
            .sensoryFeedback(.success, trigger: savedCount)
            .tint(theme.tint)
        }
    }

    private func addLink(_ raw: String) {
        guard let link = Capture.normalizedLink(raw), !links.contains(link) else { return }
        links.append(link)
        newLink = ""
    }

    private func loadPhotos() async {
        for item in photoItems {
            if let data = try? await item.loadTransferable(type: Data.self) {
                pictures.append(.init(id: UUID(), data: data))
            }
        }
        photoItems = []
    }

    private func save() {
        guard !isEmpty else { return }
        let capture = Capture.make(text: text, kind: kind, links: links,
                                   deviceName: UIDevice.current.name, in: context)
        for picture in pictures {
            capture.addPicture(picture.data, type: PictureCompression.type(of: picture.data) ?? .jpeg)
        }
        try? context.save()
        text = ""
        links = []
        newLink = ""
        pictures = []
        kind = .defaultKind
        writing = false
        savedCount += 1
    }
}
