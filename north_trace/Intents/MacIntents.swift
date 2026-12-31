//
//  MacIntents.swift
//  north_trace
//
//  Siri and Shortcuts on the Mac (Phase 10b, file 114, from Helix 1's
//  Services/HelixIntents.swift): New Task, New Note, Show Today and Open Project. Each change
//  goes through Core's functions as one named undo step, on the app's one context. Changes
//  from Helix:
//  - Navigation goes through the window's router (`IntentHandoff`), never a notification with
//    a name in `userInfo`. Open Project takes a `ProjectEntity`, found by id.
//  - `supportedModes` says where each runs: New Task in the background; the others open the
//    app. Helix used `openAppWhenRun`, deprecated since macOS 26.
//  - New Note opens the new note.
//  Dropped: Add Reminder to Note, which found its note by an exact title (a note is linked to a
//  task from the task's screen); the 1–4 priority number (tasks are given a priority on their
//  screen); and the Focus filter shortcut (Focus filters are a dropped feature).
//

import AppIntents
import Core
import Foundation
import SwiftData

struct NewTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "New Task"
    static let description = IntentDescription("Adds a task to NorthTrace.", categoryName: "Tasks")
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Title", requestValueDialog: "What do you need to do?")
    var taskTitle: String

    @Parameter(title: "Due Date")
    var dueDate: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$taskTitle) to NorthTrace") { \.$dueDate }
    }

    @MainActor
    func perform() async throws -> some ProvidesDialog {
        let title = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw $taskTitle.needsValueError("What do you need to do?") }
        guard let context = NorthTraceApp.mainContext else { throw NorthTraceIntentError.libraryUnavailable }
        UndoStep.perform(String(localized: "New Task"), undoManager: context.undoManager) {
            let task = UserTask(title: title, dueDate: dueDate)
            context.insert(task)
        }
        try context.save()
        return .result(dialog: "Added “\(title)” to NorthTrace.")
    }
}

struct NewNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "New Note"
    static let description = IntentDescription("Makes a note in NorthTrace and opens it.", categoryName: "Notes")
    static var supportedModes: IntentModes { .foreground }

    @Parameter(title: "Title")
    var noteTitle: String?

    @Parameter(title: "Text")
    var text: String?

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let context = NorthTraceApp.mainContext else { throw NorthTraceIntentError.libraryUnavailable }
        let note = UndoStep.perform(String(localized: "New Note"), undoManager: context.undoManager) {
            let note = Note.makeNew(type: .note, context: context)
            note.rename(to: noteTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
            if let text, !text.isEmpty { note.edit(markdown: text, by: .thisMac) }
            return note
        }
        // Saved before its id is kept anywhere (an unsaved id is temporary).
        try context.save()
        IntentHandoff.shared.pending = .item(.note(note.id))
        return .result()
    }
}

struct ShowTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Today"
    static let description = IntentDescription("Opens NorthTrace to Today.", categoryName: "Navigation")
    static var supportedModes: IntentModes { .foreground }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentHandoff.shared.pending = .section(.today)
        return .result()
    }
}

struct OpenProjectIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Project"
    static let description = IntentDescription("Opens a project's page in NorthTrace.", categoryName: "Navigation")
    static var supportedModes: IntentModes { .foreground }

    @Parameter(title: "Project")
    var project: ProjectEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentHandoff.shared.pending = .section(.project(project.id))
        return .result()
    }
}

struct NorthTraceMacShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewTaskIntent(),
            phrases: ["Add a task in \(.applicationName)", "New task in \(.applicationName)"],
            shortTitle: "New Task",
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: NewNoteIntent(),
            phrases: ["New note in \(.applicationName)", "Make a note in \(.applicationName)"],
            shortTitle: "New Note",
            systemImageName: "note.text.badge.plus"
        )
        AppShortcut(
            intent: ShowTodayIntent(),
            phrases: ["Show today in \(.applicationName)", "Open \(.applicationName) to today"],
            shortTitle: "Show Today",
            systemImageName: "sun.max"
        )
        AppShortcut(
            intent: OpenProjectIntent(),
            phrases: ["Open \(\.$project) in \(.applicationName)", "Open a project in \(.applicationName)"],
            shortTitle: "Open Project",
            systemImageName: "folder"
        )
    }
}

/// What a NorthTrace action says when it can't run.
enum NorthTraceIntentError: Error, CustomLocalizedStringResourceConvertible {
    /// The library didn't open (NorthTrace shows why when it's opened).
    case libraryUnavailable

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .libraryUnavailable: "NorthTrace couldn't open your library. Open NorthTrace to see why."
        }
    }
}
