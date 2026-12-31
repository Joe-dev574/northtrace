//
//  TodaySections.swift
//  north_trace
//
//  Phase 7, file 85 (split from Helix 1's TodayHubView.swift): the Today screen's sections:
//  Due Today, Task Health, Projects, Saved Today / Recent Notes and Dev. Each opens what it
//  shows through the router. Changes from Helix:
//  - Tiles open the sidebar's own lists (`router.select`); Helix called back to its parent
//    with a `TaskFilter`, and "To sort" opened a task filter for its Capture bucket. Here it's
//    Capture's own section.
//  - Rows open their item (`router.show`); Helix set a `ContentItem` on macOS and pushed a
//    screen on iOS.
//  - Colours are Design's (`danger`, `attention`) and the theme's tint; Helix hard-coded red,
//    indigo, purple and blue, whatever the theme.
//  - Counts have plural forms ("1 note"), and Projects shows every active project (Helix
//    showed six, then a "View all" that only its parent could follow).
//  - Dev is shown only when there's something in it (the Dev module is optional, AGENTS).
//

import Core
import Design
import SwiftUI

/// Tasks due today, overdue ones first.
struct TodayDueCard: View {
    let tasks: [UserTask]
    let folders: [Folder]
    let projects: [Project]
    let theme: WorkspaceTheme
    let newTask: () -> Void

    @Environment(AppRouter.self) private var router

    var body: some View {
        TodayCard(theme: theme) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if tasks.isEmpty {
                    HStack {
                        Label("You're all clear: nothing is due today.", systemImage: "checkmark.circle")
                            .font(.callout)
                            .foregroundStyle(theme.secondaryText)
                        Spacer()
                        Button("New Task…", action: newTask)
                    }
                } else {
                    ForEach(tasks) { task in
                        TaskRow(task: task, folders: folders, projects: projects)
                            .contentShape(.rect)
                            .onTapGesture { router.show(.task(task.id)) }
                            // The row has its own tick button, so it can't be a button itself;
                            // VoiceOver opens the task with this action (Phase 11 pass).
                            .accessibilityAction(named: Text("Open Task")) { router.show(.task(task.id)) }
                        if task.id != tasks.last?.id { Divider() }
                    }
                }
            }
        }
    }
}

/// The task lists' counts, each opening its list.
struct TodayTaskHealth: View {
    let snapshot: TodaySnapshot
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Spacing.sm)], spacing: Spacing.sm) {
            TodayMetricTile(title: String(localized: "Open"), value: snapshot.tasks.allTasks,
                            systemImage: "list.bullet", tint: theme.tint, theme: theme) { router.select(.allTasks) }
            TodayMetricTile(title: String(localized: "Overdue"), value: snapshot.tasks.overdue,
                            systemImage: "exclamationmark.triangle", tint: .danger, theme: theme) { router.select(.overdue) }
            TodayMetricTile(title: String(localized: "Upcoming"), value: snapshot.tasks.upcoming,
                            systemImage: "clock", tint: .attention, theme: theme) { router.select(.upcoming) }
            TodayMetricTile(title: String(localized: "Flagged"), value: snapshot.tasks.flagged,
                            systemImage: "flag.fill", tint: theme.tint, theme: theme) { router.select(.flagged) }
            TodayMetricTile(title: String(localized: "To Sort"), value: snapshot.capturesWaiting,
                            systemImage: "tray.and.arrow.down", tint: theme.tint, theme: theme) { router.select(.capture) }
        }
    }
}

/// Every active project as a card that opens its page.
struct TodayProjects: View {
    let projects: [Project]
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router

    var body: some View {
        if projects.isEmpty {
            TodayCard(theme: theme) {
                ContentUnavailableView {
                    Label("Start Your First Project", systemImage: "folder.badge.plus")
                } description: {
                    Text("Projects group related notes and tasks. Make one with New Project in the sidebar (⌃⌘P).")
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: Spacing.sm)], spacing: Spacing.sm) {
                ForEach(projects) { project in
                    Button { router.select(.project(project.id)) } label: {
                        projectCard(project)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func projectCard(_ project: Project) -> some View {
        let overdue = project.overdueTaskCount()
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                Text(project.title.isEmpty ? String(localized: "Untitled Project") : project.title)
                    .font(.cardTitle)
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: Spacing.xs)
                if project.isTargetOverdue() {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.attention)
                        .accessibilityLabel(Text("Target date passed"))
                }
                if let phase = project.phase?.trimmingCharacters(in: .whitespacesAndNewlines), !phase.isEmpty {
                    StatusBadge(phase, tint: theme.tint)
                }
            }
            ProgressView(value: project.progress).tint(theme.tint)
            HStack(spacing: Spacing.sm) {
                Text("\(project.openTaskCount) open")
                Text("\(overdue) overdue").foregroundStyle(overdue > 0 ? AnyShapeStyle(.danger) : AnyShapeStyle(theme.secondaryText))
                Text("\(project.noteCount) notes")
                Spacer(minLength: Spacing.xs)
                if let target = project.targetDate {
                    Text(target, format: .dateTime.month(.abbreviated).day())
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(theme.secondaryText)
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(theme)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Notes written today, or the latest ones when there are none yet.
struct TodayNotes: View {
    let notes: [Note]
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router

    var body: some View {
        TodayCard(theme: theme) {
            if notes.isEmpty {
                Label("Notes you write will show here. Make one with New Note in Notes.", systemImage: "square.and.pencil")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
            } else {
                VStack(spacing: 0) {
                    ForEach(notes) { note in
                        Button { router.show(.note(note.id)) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                                    Text(note.title.isEmpty ? String(localized: "Untitled Note") : note.title)
                                        .foregroundStyle(theme.primaryText)
                                        .lineLimit(1)
                                    Text(note.updatedAt, style: .relative)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(theme.secondaryText)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(theme.secondaryText)
                                    .accessibilityHidden(true)
                            }
                            .padding(.vertical, Spacing.sm)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        if note.id != notes.last?.id { Divider() }
                    }
                }
            }
        }
    }
}

/// The Dev module's counts, each opening its list.
struct TodayDevHealth: View {
    let dev: DevBadges
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: Spacing.sm)], spacing: Spacing.sm) {
            TodayMetricTile(title: String(localized: "Plans in Progress"), value: dev.plans,
                            systemImage: "hammer", tint: theme.tint, theme: theme) { router.select(.plans) }
            TodayMetricTile(title: String(localized: "Open Issues"), value: dev.openIssues,
                            systemImage: "ant", tint: .danger, theme: theme) { router.select(.issues) }
            TodayMetricTile(title: String(localized: "Decisions in Effect"), value: dev.decisions,
                            systemImage: "lightbulb", tint: theme.tint, theme: theme) { router.select(.decisions) }
        }
    }
}
