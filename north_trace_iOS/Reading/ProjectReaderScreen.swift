//
//  ProjectReaderScreen.swift
//  north_trace_iOS
//
//  One project on iPhone and iPad, read-only (Phase 10c): its phase and target date, how far
//  its tasks have come, and its open tasks, notes, build plans, open issues and releases, each
//  opening in its reader. Projects are changed on the Mac.
//

import Core
import Design
import SwiftUI

struct ProjectReaderScreen: View {
    let project: Project

    var body: some View {
        let now = Date.now
        let openTasks = TaskListing.sorted((project.tasks ?? []).filter { $0.isLive && !$0.isCompleted }, by: .due)
        let notes = NoteListing.sorted((project.notes ?? []).filter { !$0.isInTrash }, by: .updated)
        let plans = (project.buildPlans ?? []).filter { !$0.isInTrash }.sorted { $0.updatedAt > $1.updatedAt }
        let issues = (project.issues ?? []).filter { !$0.isInTrash && $0.status.isOpen }
            .sorted(by: IssueLog.severityThenNewest)
        let releases = (project.releases ?? []).filter { !$0.isInTrash }.sorted(by: Release.newestFirst)
        List {
            Section {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(project.title.isEmpty ? String(localized: "Untitled Project") : project.title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle = project.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .foregroundStyle(.secondary)
                    }
                }
                if let phase = project.phase, !phase.isEmpty {
                    LabeledContent("Phase", value: phase)
                }
                if let target = project.targetDate {
                    LabeledContent("Target") {
                        Text(target.formatted(date: .abbreviated, time: .omitted))
                            .foregroundStyle(project.isTargetOverdue(now: now) ? AnyShapeStyle(.danger) : AnyShapeStyle(.secondary))
                    }
                }
                if project.taskCount > 0 {
                    LabeledContent("Tasks") {
                        Text("\(project.completedTaskCount) of \(project.taskCount) done")
                    }
                    ProgressView(value: project.progress)
                        .accessibilityHidden(true)
                }
                if project.isArchived {
                    Label("Archived", systemImage: "archivebox")
                        .foregroundStyle(.secondary)
                }
            }

            if !openTasks.isEmpty {
                Section("Open Tasks") {
                    ForEach(openTasks) { TaskLink(task: $0, now: now) }
                }
            }
            if !notes.isEmpty {
                Section("Notes") {
                    ForEach(notes) { NoteLink(note: $0) }
                }
            }
            if !plans.isEmpty {
                Section("Build Plans") {
                    ForEach(plans) { PlanLink(plan: $0) }
                }
            }
            if !issues.isEmpty {
                Section("Open Issues") {
                    ForEach(issues) { IssueLink(issue: $0) }
                }
            }
            if !releases.isEmpty {
                Section("Releases") {
                    ForEach(releases) { ReleaseLink(release: $0) }
                }
            }
        }
        .navigationTitle("Project")
        .navigationBarTitleDisplayMode(.inline)
    }
}
