//
//  ProjectReleasesTimeline.swift
//  north_trace
//
//  Ported from Helix 1's Views/Project/ProjectReleasesTimeline.swift (Phase 8, file 95): the
//  project page's Releases segment, every version of the app as a timeline (1.0 → 1.0.1 Hotfix
//  → 1.1), with its status, release date, rejections, plans and the first line of What's New.
//  Embedded in the project page, so it reads the page's search and adds no toolbar items.
//  Changes from Helix:
//  - Which releases, and their order, come from Core's `ReleaseListing` (live releases only;
//    Helix showed trashed ones), searched word by word.
//  - The order (newest or oldest first) is remembered (`releases.oldestFirst`); Helix kept it
//    for the page's life only.
//  - Selection is the router's; the counts have plural forms, and colours come from the theme
//    and Design (Helix used fixed red and grey).
//

import Core
import Design
import SwiftData
import SwiftUI

struct ProjectReleasesTimeline: View {
    let project: Project
    let controls: ProjectListControls
    /// Opens the page's New Release sheet.
    let newRelease: () -> Void

    static let oldestFirstKey = "releases.oldestFirst"

    @Environment(AppRouter.self) private var router
    @AppStorage(ProjectReleasesTimeline.oldestFirstKey) private var oldestFirst = false
    @Query(filter: #Predicate<Release> { $0.deletedAt == nil }) private var releases: [Release]

    var body: some View {
        let newestFirst = ReleaseListing.groups(releases, projectID: project.id, query: controls.query).flatMap(\.releases)
        let shown = oldestFirst ? Array(newestFirst.reversed()) : newestFirst
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, release in
                TimelineRow(release: release, isFirst: index == 0, isLast: index == shown.count - 1)
                    .tag(NavigationTarget.release(release.id))
                    .themedSelection(NavigationTarget.release(release.id), router: router)
            }
        }
        .scrollContentBackground(.hidden)
        .overlay {
            if shown.isEmpty {
                if !controls.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    ContentUnavailableView.search(text: controls.query)
                } else {
                    ContentUnavailableView {
                        Label("No Releases Yet", systemImage: "shippingbox")
                    } description: {
                        Text("Each App Store version of \(project.title), the first release and then every update and hotfix, becomes a step on this timeline.")
                    } actions: {
                        Button("New Release…", action: newRelease)
                    }
                }
            }
        }
    }
}

/// One version on the timeline: a status symbol on a connecting line, then the version, kind
/// and date, the What's New headline, rejections and plans.
private struct TimelineRow: View {
    let release: Release
    let isFirst: Bool
    let isLast: Bool

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @ScaledMetric(relativeTo: .body) private var dotSize: CGFloat = 22

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let line = theme.strokeColor
        HStack(alignment: .top, spacing: Spacing.sm) {
            // The connector: a line above and below the symbol, left out at the ends.
            VStack(spacing: 0) {
                Rectangle().fill(isFirst ? Color.clear : line).frame(width: 2, height: Spacing.sm)
                Image(systemName: release.status.systemImage)
                    .fontWeight(.semibold)
                    .foregroundStyle(release.status.tint(theme))
                    .frame(width: dotSize, height: dotSize)
                Rectangle().fill(isLast ? Color.clear : line).frame(width: 2).frame(maxHeight: .infinity)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.sm) {
                    Text(release.version)
                        .font(.headline.monospacedDigit())
                    StatusBadge(release.kind.displayName, systemImage: release.kind.systemImage, tint: theme.secondaryTextColor)
                    Spacer()
                    Group {
                        if let released = release.releasedAt {
                            Text("Released \(released, format: .dateTime.day().month(.abbreviated).year())")
                                .foregroundStyle(theme.secondaryText)
                        } else {
                            Text(release.status.displayName)
                                .foregroundStyle(release.status.tint(theme))
                        }
                    }
                    .font(.caption)
                }
                if let headline = release.whatsNewHeadline {
                    Text(headline)
                        .font(.callout)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(2)
                }
                HStack(spacing: Spacing.sm) {
                    if release.rejectionCount > 0 {
                        Label { Text("\(release.rejectionCount) rejections") } icon: { Image(systemName: "xmark.octagon") }
                            .foregroundStyle(.danger)
                    }
                    if !release.livePlans.isEmpty {
                        Label { Text("\(release.livePlans.count) plans") } icon: { Image(systemName: "doc.text.below.ecg") }
                            .foregroundStyle(theme.secondaryText)
                    }
                }
                .font(.caption)
            }
            .padding(.vertical, Spacing.xs + 2)
        }
        .accessibilityElement(children: .combine)
    }
}
