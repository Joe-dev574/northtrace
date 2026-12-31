//
//  UserTask+List.swift
//  Core
//
//  The rules behind the task lists, New Task and the task screen (Phase 6, file 76), taken out
//  of Helix 1's TaskListView.swift, NewTaskSheet.swift and TaskDetailView.swift so they're
//  tested without a screen. Changes from Helix:
//  - Which tasks each list holds is one rule (`TaskListing.split`), using the model's own
//    rules: Upcoming is `isUpcoming` (decision 8DD62E19), Overdue is `isOverdue`. Helix
//    rebuilt both with dates in the view and force-unwrapped the calendar arithmetic.
//  - A task made in a list belongs to it (`TaskListing.Scope.newTaskDefaults`): flagged in
//    Flagged, tagged in a tag's list, filed in a folder's. Helix set only a project's project
//    and Today's due date, so a task added to Flagged or a tag's list disappeared at once.
//  - Sort orders have stable names (`TaskSortOrder`), and the choice is kept; Helix stored the
//    English menu text in `@State`, reset at every launch.
//  - The filter searches the title, details, project and tags, ignoring case and accents.
//  - Title, details and due date change through the model, so the edit date moves once per
//    real change. Helix's task screen bound its fields to the task and, in `.onChange`, set
//    `updatedAt` and pushed the task to Reminders on every keystroke.
//

import Foundation
import SwiftData

/// How a task list is ordered. Stored (in the app's settings); never rename the raw values.
public nonisolated enum TaskSortOrder: String, CaseIterable, Identifiable, Sendable {
    case due
    case priority
    case title
    case created
    /// The order people drag tasks into (`UserTask.sortIndex`).
    case manual

    public static let defaultOrder = TaskSortOrder.due

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .due: String(localized: "Due Date", bundle: .module)
        case .priority: String(localized: "Priority", bundle: .module)
        case .title: String(localized: "Title", bundle: .module)
        case .created: String(localized: "Date Created", bundle: .module)
        case .manual: String(localized: "Manually", bundle: .module)
        }
    }
}

public nonisolated enum TaskListing {

    /// Which tasks a list shows.
    public enum Scope: Equatable, Sendable {
        /// Every task: open ones, then the completed ones in their own group.
        case all
        /// Open tasks due in the next 7 days (`UserTask.isUpcoming`).
        case upcoming
        /// Open tasks whose due date has passed.
        case overdue
        /// Open flagged tasks.
        case flagged
        case project(UUID)
        case folder(UUID)
        case tag(UUID)

        /// Whether the list has a Completed group (lists of everything in a place do; the
        /// time-based and Flagged lists are about what's still to do).
        public var showsCompleted: Bool {
            switch self {
            case .all, .project, .folder, .tag: true
            case .upcoming, .overdue, .flagged: false
            }
        }

        /// Whether a new task can belong here. Overdue can't hold a new task (it's due in the
        /// past only by waiting), so its New Task is greyed out.
        public var acceptsNewTasks: Bool { self != .overdue }
    }

    /// The tasks `scope` shows: open ones, and completed ones when it has that group.
    /// Tasks in the Trash are never shown.
    public static func split(_ tasks: [UserTask], for scope: Scope, now: Date = .now,
                             calendar: Calendar = .current) -> (open: [UserTask], completed: [UserTask]) {
        let inScope = tasks.filter { task in
            guard !task.isInTrash else { return false }
            switch scope {
            case .all: return true
            case .upcoming: return task.isUpcoming(now: now, calendar: calendar)
            case .overdue: return task.isOverdue(now: now)
            case .flagged: return task.isFlagged && !task.isCompleted
            case .project(let id): return task.project?.id == id
            case .folder(let id): return task.folder?.id == id
            case .tag(let id): return (task.tags ?? []).contains { $0.id == id }
            }
        }
        let open = inScope.filter { !$0.isCompleted }
        let completed = scope.showsCompleted ? inScope.filter(\.isCompleted) : []
        return (open, completed)
    }

    /// `tasks` in `order`. Ties fall back to the id, so the order is the same on every redraw
    /// and every device. Tasks without a due date sort after dated ones.
    public static func sorted(_ tasks: [UserTask], by order: TaskSortOrder) -> [UserTask] {
        tasks.sorted { lhs, rhs in
            switch order {
            case .due where lhs.dueDate != rhs.dueDate:
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            case .priority where lhs.priority != rhs.priority:
                return lhs.priority.rawValue < rhs.priority.rawValue
            case .created where lhs.createdAt != rhs.createdAt:
                return lhs.createdAt > rhs.createdAt
            case .manual where lhs.sortIndex != rhs.sortIndex:
                return lhs.sortIndex < rhs.sortIndex
            case .title:
                let order = lhs.title.localizedStandardCompare(rhs.title)
                if order != .orderedSame { return order == .orderedAscending }
            default: break
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    /// The tasks whose title, details, project or tags contain every word of `query` (any
    /// case, any accents). A blank query keeps them all.
    public static func matching(_ tasks: [UserTask], query: String) -> [UserTask] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return tasks }
        return tasks.filter { task in
            let haystack = ([task.title, task.details ?? "", task.project?.title ?? ""]
                            + (task.tags ?? []).map(\.name)).joined(separator: "\n")
            return words.allSatisfy { haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// Puts `tasks` (shown in manual order) into the order a drag made. Only tasks whose place
    /// changed are touched, so a drag doesn't re-sync the whole list.
    public static func move(_ tasks: [UserTask], fromOffsets source: IndexSet, toOffset destination: Int) {
        var reordered = tasks
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, task) in reordered.enumerated() where task.sortIndex != index {
            task.sortIndex = index
            task.touch()
        }
    }
}

extension UserTask {

    /// A new task titled `title`, belonging to the list it's made in (see `Scope`), at the top
    /// of a manually ordered list. Returns `nil` for a blank title.
    @MainActor
    public static func makeNew(titled title: String, in scope: TaskListing.Scope, dueDate: Date? = nil,
                               priority: TaskPriority = .defaultPriority, project: Project? = nil,
                               context: ModelContext) -> UserTask? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let task = UserTask(title: trimmed, dueDate: dueDate, priority: priority)
        let lowest = (try? context.fetch(FetchDescriptor<UserTask>(sortBy: [SortDescriptor(\.sortIndex)])).first?.sortIndex) ?? 0
        task.sortIndex = lowest - 1
        context.insert(task)
        task.assign(to: project)
        switch scope {
        case .flagged:
            task.isFlagged = true
        case .project(let id):
            if project == nil { task.assign(to: Self.fetch(Project.self, id, in: context)) }
        case .folder(let id):
            task.file(in: Self.fetch(Folder.self, id, in: context))
        case .tag(let id):
            if let tag = Self.fetch(Tag.self, id, in: context) { task.addTag(tag) }
        case .all, .upcoming, .overdue:
            break
        }
        return task
    }

    /// The live record with `id`, for the list a task is made in.
    @MainActor
    private static func fetch<Record: PersistentModel & SyncedRecord>(_ type: Record.Type, _ id: UUID,
                                                                       in context: ModelContext) -> Record? {
        ((try? context.fetch(FetchDescriptor<Record>())) ?? []).first { $0.id == id && !$0.isInTrash }
    }

    /// Sets the title the person typed; unchanged text changes nothing.
    public func rename(to newTitle: String, at date: Date = .now) {
        guard newTitle != title else { return }
        title = newTitle
        touch(at: date)
    }

    /// Sets the details; empty details are stored as none.
    public func setDetails(_ text: String, at date: Date = .now) {
        let stored: String? = text.isEmpty ? nil : text
        guard stored != details else { return }
        details = stored
        touch(at: date)
    }

    public func setDueDate(_ newDate: Date?, at date: Date = .now) {
        guard newDate != dueDate else { return }
        dueDate = newDate
        touch(at: date)
    }
}
