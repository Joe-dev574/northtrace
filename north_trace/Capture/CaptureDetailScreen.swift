//
//  CaptureDetailScreen.swift
//  north_trace
//
//  One capture on the Mac (Phase 10, file 112): its kind, its words, its pictures and links,
//  and the choices for sorting it, with the kind's suggestion first. Sorting files the new
//  item in the chosen project, moves the capture to the Trash (as Helix did, so nothing is
//  lost) and opens the new item, all as one undo step. The capture's words are read here;
//  they're edited on the iPhone or iPad, where they were captured (Phase 10b).
//

import AppKit
import Core
import Design
import SwiftData
import SwiftUI

struct CaptureDetailScreen: View {
    let capture: Capture

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]
    @State private var project: Project?

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let suggested = Capture.SortAction.suggested(for: capture.kind)
        Form {
            Section {
                Picker("Kind", selection: Binding(get: { capture.kind }, set: { kind in
                    UndoStep.perform(String(localized: "Change Kind"), undoManager: context.undoManager) {
                        capture.kind = kind
                    }
                })) {
                    ForEach(CaptureKind.allCases) { kind in
                        Label(kind.displayName, systemImage: kind.systemImage).tag(kind)
                    }
                }
                Text(capture.text.isEmpty ? String(localized: "No words, just what's attached.") : capture.text)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(CaptureSorting.origin(of: capture))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            let pictures = (capture.pictures ?? []).filter(\.isImage)
            if !pictures.isEmpty {
                Section("Pictures") {
                    ScrollView(.horizontal) {
                        HStack(spacing: Spacing.sm) {
                            ForEach(pictures) { picture in
                                if let image = NSImage(data: picture.data) {
                                    Image(nsImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 120, height: 120)
                                        .clipShape(.rect(cornerRadius: Radius.chip))
                                        .accessibilityLabel(Text(picture.filename))
                                }
                            }
                        }
                    }
                    Text("Pictures go with the capture when you make a note, or into a note of their own for an issue.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !capture.links.isEmpty {
                Section("Links") {
                    ForEach(capture.links, id: \.self) { link in
                        if let url = URL(string: link), url.scheme == "http" || url.scheme == "https" {
                            Link(link, destination: url)
                        } else {
                            Text(link).textSelection(.enabled)
                        }
                    }
                }
            }

            Section {
                Picker("Project", selection: $project) {
                    Text("None").tag(Project?.none)
                    ForEach(projects) { project in
                        Text(project.title).tag(Project?.some(project))
                    }
                }
                ForEach([suggested] + Capture.SortAction.allCases.filter { $0 != suggested }) { action in
                    sortButton(action, isSuggested: action == suggested)
                }
            } header: {
                Text("Sort")
            } footer: {
                Text("The capture moves to the Trash once it's sorted, so you can still restore it. Edit ▸ Undo takes the whole step back.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Move to Trash", systemImage: "trash", role: .destructive) {
                    UndoStep.perform(String(localized: "Discard Capture"), undoManager: context.undoManager) {
                        capture.discard()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .tint(theme.tint)
        .navigationTitle(capture.titleLine.isEmpty ? capture.kind.displayName : capture.titleLine)
    }

    @ViewBuilder
    private func sortButton(_ action: Capture.SortAction, isSuggested: Bool) -> some View {
        let button = Button(CaptureSorting.title(for: action, suggested: isSuggested), systemImage: action.systemImage) {
            let target = CaptureSorting.sort(capture, as: action, in: project, context: context)
            router.show(target)
        }
        if isSuggested {
            button.buttonStyle(.borderedProminent)
        } else {
            button
        }
    }
}
