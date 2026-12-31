//
//  ProjectHeader.swift
//  north_trace
//
//  Ported from Helix 1's ProjectHeaderView.swift (Phase 7, file 82): a project's phase, task
//  progress and target date, at the top of its task list. Changes from Helix:
//  - The counts are the project's live tasks (`taskCount`, `completedTaskCount`, Core); Helix
//    counted trashed tasks too, so a project could read "3 of 9" with three tasks left.
//  - "3 of 8 tasks done" has plural forms in the String Catalog, and the percentage is
//    formatted for the person's locale (Helix built "\(Int(progress * 100))%").
//  - A target date that has passed says so, in the danger colour (`isTargetOverdue`).
//  - The phase is a `StatusBadge` in the theme's tint; Helix hard-coded blue.
//

import Core
import Design
import SwiftUI

struct ProjectHeader: View {
    let project: Project
    let theme: WorkspaceTheme

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if let phase = project.phase?.trimmingCharacters(in: .whitespacesAndNewlines), !phase.isEmpty {
                StatusBadge(phase, tint: theme.tint)
            }
            ProgressView(value: project.progress) {
                HStack {
                    Text("\(project.completedTaskCount) of \(project.taskCount) tasks done")
                    Spacer()
                    Text(project.progress, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
            }
            if let target = project.targetDate {
                let isOverdue = project.isTargetOverdue()
                Label {
                    if isOverdue {
                        Text("Target \(target, format: .dateTime.month(.abbreviated).day().year()), passed")
                    } else {
                        Text("Target \(target, format: .dateTime.month(.abbreviated).day().year())")
                    }
                } icon: {
                    Image(systemName: "flag")
                }
                .font(.caption)
                .foregroundStyle(isOverdue ? AnyShapeStyle(.danger) : AnyShapeStyle(theme.secondaryText))
            }
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}
