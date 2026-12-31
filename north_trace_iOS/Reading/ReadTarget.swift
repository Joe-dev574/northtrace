//
//  ReadTarget.swift
//  north_trace_iOS
//
//  What the iPhone and iPad can open (Phase 10c), as a typed navigation value: every
//  link is `NavigationLink(value:)`, and `ReadingSplitView` decides where it opens (the
//  detail column on a wide iPad, the same stack on iPhone). A task opened here can be ticked
//  and rescheduled; a new task is saved before anything keeps its id.
//

import Core
import Design
import SwiftData
import SwiftUI

enum ReadTarget: Hashable {
    case note(Note)
    case task(UserTask)
    case project(Project)
    case plan(BuildPlan)
    case issue(IssueLog)
    case decision(Decision)
    case release(Release)
    case constitution(Constitution)
    case help(HelpTopic)
    case helpContents
    case devGlance

    /// The read-only screen for the target.
    @ViewBuilder
    var screen: some View {
        switch self {
        case .note(let note): NoteReaderScreen(note: note)
        case .task(let task): TaskReaderScreen(task: task)
        case .project(let project): ProjectReaderScreen(project: project)
        case .plan(let plan): PlanReaderScreen(plan: plan)
        case .issue(let issue): IssueReaderScreen(issue: issue)
        case .decision(let decision): DecisionReaderScreen(decision: decision)
        case .release(let release): ReleaseReaderScreen(release: release)
        case .constitution(let constitution): ConstitutionReaderScreen(constitution: constitution)
        case .help(let topic): HelpPageReaderScreen(topic: topic)
        case .helpContents: HelpContentsScreen()
        case .devGlance: DevGlanceScreen()
        }
    }
}

/// A tab's list beside the item it opened: two columns when the window is wide (iPad, the
/// unfolded foldable iPhone, a wide Stage Manager window), one stack when it's narrow
/// (iPhone, Slide Over). Links in the list choose what the detail column shows; links inside
/// a reader go deeper in the detail column.
struct ReadingSplitView<Sidebar: View>: View {
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    /// Whether this split view opens a tapped Spotlight result (`PhoneHandoff`): Search's does.
    var takesHandoff = false
    @ViewBuilder let list: (Binding<ReadTarget?>) -> Sidebar

    @Environment(\.modelContext) private var context

    @State private var selection: ReadTarget?
    @State private var path: [ReadTarget] = []

    var body: some View {
        NavigationSplitView {
            list($selection)
        } detail: {
            NavigationStack(path: $path) {
                Group {
                    if let selection {
                        selection.screen
                    } else {
                        ContentUnavailableView("Nothing Open", systemImage: "doc.text.magnifyingglass",
                                               description: Text("Choose something in the list to read it here."))
                    }
                }
                .navigationDestination(for: ReadTarget.self) { $0.screen }
            }
        }
        // A new choice in the list starts the detail column afresh.
        .onChange(of: selection) { path = [] }
        .onAppear { openHandoff() }
        .onChange(of: PhoneHandoff.shared.pending) { openHandoff() }
        .tint(WorkspaceTheme(storedValue: storedTheme).tint)
    }

    private func openHandoff() {
        guard takesHandoff, let target = PhoneHandoff.shared.take(in: context) else { return }
        selection = target
    }
}
