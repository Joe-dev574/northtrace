//
//  CaptureEditScreen.swift
//  north_trace_iOS
//
//  Changing a capture that's still waiting to be sorted (Phase 10b, file 113): its kind, its
//  words, its links and its pictures. Changes are made to the capture itself through Core's
//  functions and sync to the Mac; there's no Save button. Helix Capture's waiting list could
//  only be read. Delete moves it to the Trash, which keeps it for 7 days.
//

import Core
import Design
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct CaptureEditScreen: View {
    let capture: Capture

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var newLink = ""
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showsCamera = false

    var body: some View {
        Form {
            Section {
                Picker("Kind", selection: Binding(get: { capture.kind }, set: { capture.kind = $0 })) {
                    ForEach(CaptureKind.allCases) { kind in
                        Label(kind.displayName, systemImage: kind.systemImage).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                TextField("What's on your mind?", text: $text, axis: .vertical)
                    .lineLimit(3...12)
                    .onChange(of: text) { capture.edit(text: text) }
            }

            Section("Links") {
                ForEach(capture.links, id: \.self) { link in
                    Text(link).lineLimit(1).truncationMode(.middle)
                }
                .onDelete { offsets in
                    for link in offsets.map({ capture.links[$0] }) { capture.removeLink(link) }
                }
                HStack {
                    TextField("Add a link", text: $newLink)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { if capture.addLink(newLink) { newLink = "" } }
                    PasteButton(payloadType: URL.self) { urls in
                        for url in urls { capture.addLink(url.absoluteString) }
                    }
                    .labelStyle(.iconOnly)
                }
            }

            let pictures = capture.livePictures
            Section("Pictures") {
                if !pictures.isEmpty {
                    CapturePictureStrip(items: pictures.map { .init(id: $0.id, data: $0.data) }) { id in
                        if let picture = pictures.first(where: { $0.id == id }) { capture.removePicture(picture) }
                    }
                }
                CapturePictureButtons(photoItems: $photoItems, showsCamera: $showsCamera)
            }

            Section {
                Button("Delete Capture", systemImage: "trash", role: .destructive) {
                    capture.discard()
                    dismiss()
                }
            } footer: {
                Text("A deleted capture waits in the Trash on your Mac for 7 days.")
            }
        }
        .navigationTitle(capture.kind.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { text = capture.text }
        .onChange(of: photoItems) { Task { await loadPhotos() } }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { data in capture.addPicture(data, type: .jpeg) }
                .ignoresSafeArea()
        }
    }

    private func loadPhotos() async {
        for item in photoItems {
            if let data = try? await item.loadTransferable(type: Data.self) {
                capture.addPicture(data, type: PictureCompression.type(of: data) ?? .jpeg)
            }
        }
        photoItems = []
    }
}
