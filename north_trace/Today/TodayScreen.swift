//
//  TodayScreen.swift
//  north_trace
//
//  Ported from Helix 1's TodayHubView.swift (Phase 7, file 85; 938 lines, split): the Today
//  screen, where the app opens. A greeting with today's counts, then Due Today, Task Health,
//  Projects, Saved Today / Recent Notes and, when there's anything in it, Dev. The sections
//  are TodaySections.swift, their parts TodayComponents.swift, the counts and lists Core's
//  `TodaySnapshot` (files 84–85, tested). Changes from Helix:
//  - The counts are the sidebar's, and overdue tasks aren't counted again as "due today".
//  - The greeting is worded here from `TodaySnapshot.Greeting`, whole sentences in the String
//    Catalog; Helix built "Good \(morning)" from English.
//  - The toolbar is fixed: Today's Note (file 87b) and New Task. No ⌘T (it's Format ▸ Show
//    Fonts); File ▸ New Task… is ⇧⌘T.
//  - The screen is titled "Today", as its sidebar row is (Helix's said "Home").
//  Dropped: Today's Calendar and the events chip (Calendar sync comes after the first release,
//  decision 138EBDF5); Configure Focus (focus filters are dropped); asking for Reminders access
//  on appear (Reminders sync starts itself, file 77); the `modelContext != nil` filters for rows deleted under a query
//  (Core skips the Trash, and rows check `isLive`); and the iOS branch.
//

import Core
import Design
import SwiftData
import SwiftUI

struct TodayScreen: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(CalendarSync.self) private var calendarSync
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @ScaledMetric(relativeTo: .body) private var readableWidth = 1100
    @State private var showsNewTask = false

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }) private var projects: [Project]
    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil }) private var tasks: [UserTask]
    @Query(filter: #Predicate<Note> { $0.deletedAt == nil }) private var notes: [Note]
    @Query(filter: #Predicate<Capture> { $0.deletedAt == nil }) private var captures: [Capture]
    @Query(filter: #Predicate<Folder> { $0.deletedAt == nil && !$0.isArchived }) private var folders: [Folder]
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil }) private var issues: [IssueLog]
    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }) private var decisions: [Decision]
    @Query(filter: #Predicate<Release> { $0.deletedAt == nil }) private var releases: [Release]
    @Query(filter: #Predicate<DevTask> { $0.deletedAt == nil }) private var devTasks: [DevTask]

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let now = Date.now
        let snapshot = TodaySnapshot(projects: projects, tasks: tasks, captures: captures, plans: plans,
                                     issues: issues, decisions: decisions, releases: releases,
                                     devTasks: devTasks, now: now)
        let dueByToday = TodaySnapshot.dueByToday(tasks, now: now)
        let todaysNotes = TodaySnapshot.notesForToday(notes, now: now)
        let hasDev = !plans.isEmpty || !issues.isEmpty || !decisions.isEmpty

        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                header(snapshot: snapshot, now: now, theme: theme)

                section(title: Text("Due Today"), theme: theme) {
                    TodayDueCard(tasks: dueByToday, folders: sortedFolders, projects: snapshot.activeProjects,
                                 theme: theme) { showsNewTask = true }
                }
                if calendarSync.status == .on {
                    // Read on each draw; `changeCount` makes Today redraw when Calendar changes.
                    let _ = calendarSync.changeCount
                    section(title: Text("Calendar"), theme: theme) {
                        TodayEvents(events: calendarSync.events(onDayOf: now), theme: theme)
                    }
                }
                section(title: Text("Task Health"),
                        subtitle: Text("\(snapshot.tasks.allTasks) open tasks across everything"), theme: theme) {
                    TodayTaskHealth(snapshot: snapshot, theme: theme)
                }
                section(title: Text("Projects"),
                        subtitle: Text("\(snapshot.activeProjects.count) active projects"), theme: theme) {
                    TodayProjects(projects: snapshot.activeProjects, theme: theme)
                }
                section(title: todaysNotes.savedToday ? Text("Saved Today") : Text("Recent Notes"),
                        subtitle: todaysNotes.savedToday ? Text("Notes you started today")
                                                         : Text("The notes you changed most recently"),
                        theme: theme) {
                    TodayNotes(notes: todaysNotes.notes, theme: theme)
                }
                if hasDev {
                    section(title: Text("Dev"), subtitle: Text("Build plans, issues and decisions"), theme: theme) {
                        TodayDevHealth(dev: snapshot.dev, theme: theme)
                    }
                }
            }
            .padding(Spacing.xl)
            .frame(maxWidth: readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .workspaceSurface(.canvas)
        .navigationTitle(SidebarSection.today.displayName ?? "")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Today's Note", systemImage: "calendar.day.timeline.left") {
                    DailyNoteOpener.open(context: context, router: router)
                }
                .help("Open today's note, started with yesterday's wins and today's tasks")
            }
            ToolbarItem(placement: .primaryAction) {
                Button("New Task", systemImage: "plus") { showsNewTask = true }
                    .help("New Task")
            }
        }
        .sheet(isPresented: $showsNewTask) {
            NewTaskSheet(scope: .all) { task in router.show(.task(task.id)) }
        }
    }

    private var sortedFolders: [Folder] {
        folders.sorted { $0.pathName.localizedStandardCompare($1.pathName) == .orderedAscending }
    }

    // MARK: - Pieces

    private func header(snapshot: TodaySnapshot, now: Date, theme: WorkspaceTheme) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(now, format: .dateTime.weekday(.wide).month(.wide).day())
                .sectionHeaderStyle(theme)
            greeting(for: now)
                .font(.largeTitle.bold())
                .foregroundStyle(theme.primaryText)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: Spacing.sm) {
                TodaySummaryChip(text: Text("\(snapshot.tasks.today) due today"), systemImage: "checklist", tint: theme.tint)
                TodaySummaryChip(text: Text("\(snapshot.tasks.overdue) overdue"), systemImage: "exclamationmark.triangle",
                                 tint: snapshot.tasks.overdue > 0 ? .danger : theme.secondaryTextColor)
                if snapshot.capturesWaiting > 0 {
                    TodaySummaryChip(text: Text("\(snapshot.capturesWaiting) to sort"), systemImage: "tray.and.arrow.down",
                                     tint: theme.tint)
                }
            }
        }
    }

    private func greeting(for now: Date) -> Text {
        switch TodaySnapshot.Greeting(hour: Calendar.current.component(.hour, from: now)) {
        case .morning: Text("Good morning")
        case .afternoon: Text("Good afternoon")
        case .evening: Text("Good evening")
        }
    }

    private func section<Content: View>(title: Text, subtitle: Text? = nil, theme: WorkspaceTheme,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm + Spacing.xs) {
            TodaySectionTitle(title: title, subtitle: subtitle, theme: theme)
            content()
        }
    }
}
