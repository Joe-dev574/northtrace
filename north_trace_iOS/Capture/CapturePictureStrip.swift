//
//  CapturePictureStrip.swift
//  north_trace_iOS
//
//  Small previews of a capture's pictures, each with a remove button (Phase 10b, file 113,
//  from Helix 1's CapturePhotoThumbnails). The previews are made with Core's
//  `PictureCompression.thumbnail`, which uses ImageIO, so a large photo is never decoded at
//  full size for a 72-point tile. Helix loaded its photos from iCloud Drive; here the bytes are
//  on the capture.
//

import Core
import Design
import PhotosUI
import SwiftUI

struct CapturePictureStrip: View {
    struct Item: Identifiable {
        let id: UUID
        let data: Data
    }

    let items: [Item]
    let remove: (UUID) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.sm) {
                ForEach(items) { item in
                    CapturePictureTile(data: item.data)
                        .overlay(alignment: .topTrailing) {
                            Button("Remove Picture", systemImage: "xmark.circle.fill") { remove(item.id) }
                                .labelStyle(.iconOnly)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .black.opacity(0.6))
                                .padding(Spacing.xs)
                        }
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

private struct CapturePictureTile: View {
    let data: Data
    @State private var thumbnail: CGImage?
    @ScaledMetric private var side: CGFloat = 72

    var body: some View {
        Group {
            if let thumbnail {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: Radius.chip))
        .accessibilityElement()
        .accessibilityLabel(Text("Picture"))
        .task(id: data) {
            let data = data
            thumbnail = await Task.detached { PictureCompression.thumbnail(of: data, maxPixelSize: 216) }.value
        }
    }
}

/// Add from Photos, or take one with the camera (only where there is one). In the form itself,
/// so they're always in view; a bottom toolbar would sit under the tab bar.
struct CapturePictureButtons: View {
    @Binding var photoItems: [PhotosPickerItem]
    @Binding var showsCamera: Bool

    var body: some View {
        PhotosPicker(selection: $photoItems, matching: .images) {
            Label("Add from Photos", systemImage: "photo.on.rectangle")
        }
        if CameraPicker.isAvailable {
            Button("Take Photo", systemImage: "camera") { showsCamera = true }
        }
    }
}
