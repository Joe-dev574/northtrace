//
//  CaptureList.swift
//  north_trace
//
//  The Mac's Capture list (Phase 10, file 112, from Helix 1's "Sort Helix Capture" menu and
//  QuickCaptureProcessor): everything captured on an iPhone or iPad that waits to be sorted,
//  newest first. Click one to see it in full and sort it (`CaptureDetailScreen`); the
//  right-click menu sorts it straight from the list. The rules are Core's (`Capture+Sorting`,
//  tested); this screen only offers them, each as one undo step.
//  Changes from Helix:
//  - Captures are their own records with a kind, pictures and links, synced by iCloud. Helix
//    stored them as tasks flagged `isJunkDrawer`, read their kind and photos from marker lines
//    in the text, and fetched the photos separately from iCloud Drive (`CaptureFileStore`, which
//    NorthTrace doesn't need).
//  - The kind suggests what to make (an idea a build plan, an issue an issue), listed first and
//    marked; nothing is filed automatically.
//

import Core
import Design
import Editor
import SwiftData
import SwiftUI

struct CaptureList: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    @Query(filter: #Predicate<Capture> { $0.deletedAt == nil }) private var captures: [Capture]

    var body: some View {
        let waiting = Capture.waiting(captures)
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            ForEach(waiting) { capture in
                CaptureRow(capture: capture)
                    .tag(NavigationTarget.capture(capture.id))
                    .themedSelection(NavigationTarget.capture(capture.id), router: router)
                    .contextMenu { menu(for: capture) }
            }
        }
        .scrollContentBackground(.hidden)
        .overlay {
            if waiting.isEmpty {
                ContentUnavailableView {
                    Label("Nothing to Sort", systemImage: "tray")
                } description: {
                    Text("Ideas, issues, inspiration and notes you capture on your iPhone or iPad wait here until you turn them into tasks, notes, build plans or issues.")
                }
            }
        }
        .navigationTitle("Capture")
    }

    @ViewBuilder
    private func menu(for capture: Capture) -> some View {
        let suggested = Capture.SortAction.suggested(for: capture.kind)
        ForEach([suggested] + Capture.SortAction.allCases.filter { $0 != suggested }) { action in
            Button(CaptureSorting.title(for: action, suggested: action == suggested), systemImage: action.systemImage) {
                CaptureSorting.sort(capture, as: action, in: nil, context: context)
            }
        }
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) {
            UndoStep.perform(String(localized: "Discard Capture"), undoManager: context.undoManager) {
                capture.discard()
            }
        }
    }
}

/// One capture: its kind, its first line, a little of the rest, and where it came from.
private struct CaptureRow: View {
    let capture: Capture

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: capture.kind.systemImage)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(capture.titleLine.isEmpty ? capture.kind.displayName : capture.titleLine)
                    .lineLimit(2)
                if !capture.body.isEmpty {
                    Text(capture.body)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Text(CaptureSorting.origin(of: capture))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Spacing.xs / 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(capture.kind.displayName): \(capture.titleLine)"))
    }
}

/// What the list and the detail screen share: the sort itself as one undo step, and the words.
enum CaptureSorting {
    /// Makes the item, files it in `project`, and trashes the capture, as one undo step.
    @discardableResult
    static func sort(_ capture: Capture, as action: Capture.SortAction, in project: Project?,
                     context: ModelContext) -> NavigationTarget {
        UndoStep.perform(String(localized: "Sort Capture"), undoManager: context.undoManager) {
            // Editor writes the note's body, so its pictures show in the text (a Compose note).
            capture.sort(as: action, in: project, by: .thisMac, richBody: NoteBodyEdits.plain(_:pictures:))
        }
    }

    /// "Make Build Plan", with "(Suggested)" on the one the kind suggests.
    static func title(for action: Capture.SortAction, suggested: Bool) -> String {
        suggested
            ? String(localized: "Make \(action.displayName) (Suggested)")
            : String(localized: "Make \(action.displayName)")
    }

    /// "Captured 2 hours ago on iPhone", with pictures and links counted.
    static func origin(of capture: Capture) -> String {
        let when = capture.capturedAt.formatted(.relative(presentation: .named))
        var parts = [capture.capturedOnDeviceName.isEmpty
                     ? String(localized: "Captured \(when)")
                     : String(localized: "Captured \(when) on \(capture.capturedOnDeviceName)")]
        let pictures = (capture.pictures ?? []).count
        if pictures > 0 { parts.append(String(localized: "\(pictures) pictures")) }
        if !capture.links.isEmpty { parts.append(String(localized: "\(capture.links.count) links")) }
        return parts.joined(separator: " · ")
    }
}
