//
//  ReleaseList.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/ReleasesView.swift (Phase 8, file 94; its New Release
//  sheet is NewReleaseSheet.swift): every App Store version, grouped by project, newest version
//  first. Which releases it shows is Core's `ReleaseListing` (tested). Changes from Helix:
//  - Selection is the router's; Helix set a `ContentItem` from a tap gesture.
//  - The toolbar is fixed: New Release (⇧⌘R, the AGENTS Dev shortcut). It can also be shown
//    inside a project's page, reading the page's search, like the issue and plan lists.
//  - Move to Trash, undoable, instead of Delete Release… with a confirmation (Dev deletion is
//    file 96). The release's plans and issues stay; they're only unlinked when it's purged.
//  - The status and outcome colours come from the theme and Design (Helix used seven fixed
//    system colours); the checklist and rejection counts are worded for VoiceOver.
//  - The search matches every word, in the version, notes, project and App Review notes.
//  The Dev help button returned with the in-app help (file 110): `HelpButton` opens the Dev page.
//

import Core
import Design
import SwiftData
import SwiftUI

struct ReleaseList: View {
    /// The project whose releases are listed, or `nil` for all.
    var project: Project?
    /// The project page's shared search, when the list is shown inside it.
    var controls: ProjectListControls?

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @State private var query = ""
    @State private var showsNewRelease = false
    @State private var trashing: DevTrashRequest?

    @Query(filter: #Predicate<Release> { $0.deletedAt == nil }) private var releases: [Release]

    private var activeQuery: String { controls?.query ?? query }

    var body: some View {
        let groups = ReleaseListing.groups(releases, projectID: project?.id, query: activeQuery)
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            ForEach(groups) { group in
                Section(group.project?.title ?? String(localized: "No Project")) {
                    ForEach(group.releases) { release in
                        ReleaseRow(release: release)
                            .tag(NavigationTarget.release(release.id))
                            .themedSelection(NavigationTarget.release(release.id), router: router)
                            .contextMenu {
                                Button("Move to Trash…", systemImage: "trash", role: .destructive) {
                                    trashing = DevTrashRequest(release)
                                }
                            }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .devTrashConfirmation($trashing)
        .overlay { emptyState(isEmpty: groups.isEmpty) }
        .modifier(StandaloneListChrome(isEmbedded: controls != nil, query: $query, prompt: Text("Filter Releases")) {
            ToolbarItem(placement: .primaryAction) {
                Button("New Release", systemImage: "plus") { showsNewRelease = true }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .help("New Release (⇧⌘R)")
            }
            ToolbarItem { HelpButton(topic: "dev") }
        })
        .navigationTitle(project.map { String(localized: "\($0.title) Releases") } ?? String(localized: "Releases"))
        .sheet(isPresented: $showsNewRelease) {
            NewReleaseSheet(project: project) { release in router.show(.release(release.id)) }
        }
    }

    @ViewBuilder
    private func emptyState(isEmpty: Bool) -> some View {
        if isEmpty {
            if !activeQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: activeQuery)
            } else {
                ContentUnavailableView {
                    Label("No Releases", systemImage: "shippingbox")
                } description: {
                    Text("A release is one App Store version: 1.0, 1.0.1, 1.1. Start one with ⇧⌘R; it suggests the next version number and adds the checklist for a first release, an update or a hotfix.")
                } actions: {
                    Button("New Release…") { showsNewRelease = true }
                }
            }
        }
    }
}

extension ReleaseStatus {
    func tint(_ theme: WorkspaceTheme) -> Color {
        switch self {
        case .preparing, .beta: theme.secondaryTextColor
        case .readyToSubmit, .approved, .released: theme.tint
        case .inReview: .attention
        case .rejected: .danger
        }
    }
}

extension ReviewOutcome {
    func tint(_ theme: WorkspaceTheme) -> Color {
        switch self {
        case .inReview, .metadataRejected: .attention
        case .approved: theme.tint
        case .rejected: .danger
        }
    }
}

/// One release: its version and kind, status, checklist, rejections and date.
private struct ReleaseRow: View {
    let release: Release

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        HStack(spacing: Spacing.sm) {
            Image(systemName: release.status.systemImage)
                .foregroundStyle(release.status.tint(theme))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                HStack(spacing: Spacing.xs) {
                    Text(release.displayTitle)
                        .fontWeight(.medium)
                        .monospacedDigit()
                    StatusBadge(release.kind.displayName, systemImage: release.kind.systemImage,
                                tint: theme.secondaryTextColor)
                }
                HStack(spacing: Spacing.sm) {
                    Text(release.status.displayName)
                        .foregroundStyle(release.status.tint(theme))
                    let progress = release.checklistProgress
                    if progress.total > 0 {
                        Label { Text("\(progress.done) of \(progress.total) checked") } icon: { Image(systemName: "checklist") }
                    }
                    if release.rejectionCount > 0 {
                        Label { Text("\(release.rejectionCount) rejections") } icon: { Image(systemName: "xmark.octagon") }
                            .foregroundStyle(.danger)
                    }
                    if let released = release.releasedAt {
                        Text(released, format: .dateTime.day().month(.abbreviated).year())
                    } else if let target = release.targetDate {
                        Text("Target \(target, format: .dateTime.day().month(.abbreviated).year())")
                            .foregroundStyle(target < Calendar.current.startOfDay(for: .now) ? Color.danger : theme.secondaryTextColor)
                    }
                }
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Spacing.xs / 2)
        .accessibilityElement(children: .combine)
    }
}
