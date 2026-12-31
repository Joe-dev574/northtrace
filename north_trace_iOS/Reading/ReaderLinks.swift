//
//  ReaderLinks.swift
//  north_trace_iOS
//
//  The rows that open an item to read on iPhone and iPad (Phase 10c): one per kind, used by
//  Search and by every reader's lists, so a note, plan or issue looks and opens the same
//  wherever it's listed. Each is a typed `ReadTarget` link; `ReadingSplitView` opens it.
//  Every destination is read-only.
//

import Core
import Design
import SwiftUI

/// A title with an optional second line and an icon.
struct ReaderRow: View {
    let title: String
    var subtitle: String?
    let systemImage: String

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Two lines each, or the whole text at the accessibility sizes, where two lines beside the
    /// icon hold only a word or two (Phase 11 check at the largest size).
    private var lines: Int? { typeSize.isAccessibilitySize ? nil : 2 }

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(title)
                    .lineLimit(lines)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(lines)
                }
            }
        } icon: {
            Image(systemName: systemImage)
        }
    }
}

struct NoteLink: View {
    let note: Note

    var body: some View {
        NavigationLink(value: ReadTarget.note(note)) {
            ReaderRow(title: note.title.isEmpty ? String(localized: "Untitled Note") : note.title,
                      subtitle: NoteListing.preview(of: note, limit: 100), systemImage: "note.text")
        }
    }
}

struct TaskLink: View {
    let task: UserTask
    let now: Date

    var body: some View {
        NavigationLink(value: ReadTarget.task(task)) {
            TaskReaderRow(task: task, now: now)
        }
    }
}

struct ProjectLink: View {
    let project: Project

    var body: some View {
        NavigationLink(value: ReadTarget.project(project)) {
            ReaderRow(title: project.title.isEmpty ? String(localized: "Untitled Project") : project.title,
                      subtitle: project.subtitle, systemImage: "square.stack.3d.up")
        }
    }
}

struct PlanLink: View {
    let plan: BuildPlan

    var body: some View {
        NavigationLink(value: ReadTarget.plan(plan)) {
            ReaderRow(title: plan.title.isEmpty ? String(localized: "Untitled Plan") : plan.title,
                      subtitle: plan.nextAction.map { String(localized: "Next: \($0.label.title)") }
                          ?? plan.status.displayName,
                      systemImage: plan.status.systemImage)
        }
    }
}

struct IssueLink: View {
    let issue: IssueLog

    var body: some View {
        NavigationLink(value: ReadTarget.issue(issue)) {
            ReaderRow(title: issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title,
                      subtitle: "\(issue.severity.displayName) · \(issue.status.displayName)",
                      systemImage: issue.severity.systemImage)
        }
    }
}

struct DecisionLink: View {
    let decision: Decision

    var body: some View {
        NavigationLink(value: ReadTarget.decision(decision)) {
            ReaderRow(title: decision.title.isEmpty ? String(localized: "Untitled Decision") : decision.title,
                      subtitle: decision.status.displayName, systemImage: decision.status.systemImage)
        }
    }
}

struct ReleaseLink: View {
    let release: Release

    var body: some View {
        NavigationLink(value: ReadTarget.release(release)) {
            ReaderRow(title: release.displayTitle, subtitle: release.status.displayName,
                      systemImage: release.status.systemImage)
        }
    }
}

struct ConstitutionLink: View {
    let constitution: Constitution

    var body: some View {
        NavigationLink(value: ReadTarget.constitution(constitution)) {
            ReaderRow(title: constitution.name, systemImage: "building.columns")
        }
    }
}

struct HelpLink: View {
    let topic: HelpTopic

    var body: some View {
        NavigationLink(value: ReadTarget.help(topic)) {
            // Some pages' summaries are just their title; don't say it twice.
            ReaderRow(title: topic.title,
                      subtitle: topic.summary.localizedCaseInsensitiveCompare(topic.title) == .orderedSame ? nil : topic.summary,
                      systemImage: "questionmark.circle")
        }
    }
}
