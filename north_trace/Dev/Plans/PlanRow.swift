//
//  PlanRow.swift
//  north_trace
//
//  Ported from the row in Helix 1's Views/Dev/BuildPlansView.swift (Phase 8, file 92): one
//  plan in the plans list, with a progress ring, its project and counts, and its next step.
//  Changes from Helix:
//  - The ring scales with Dynamic Type (`@ScaledMetric`), and its symbol uses a text style;
//    Helix drew it at a fixed 18 points with a 9-point font.
//  - Counts and the target date are worded with plural forms; the open-tasks and open-issues
//    counts have labels VoiceOver reads ("3 open tasks"), not bare numbers.
//  - A plan inside a larger one says "Part of …" instead of an unlabelled indent bar (the
//    list is grouped by stage, so a phase plan rarely sat under its parent anyway).
//  - Colours come from the stage (PlanWording) and the theme; the selection highlight is the
//    list's own. Helix painted its own and used fixed red, blue and green.
//

import Core
import Design
import SwiftUI

struct PlanRow: View {
    let plan: BuildPlan

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 20

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let tint = plan.status.tint(theme)
        let progress = plan.isEpic ? plan.rolledUpProgress : plan.progress
        HStack(spacing: Spacing.sm) {
            ZStack {
                Circle().stroke(tint.opacity(0.2), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: plan.status.systemImage)
                    .font(.caption2.weight(.semibold))
                    .imageScale(.small)
                    .foregroundStyle(tint)
            }
            .frame(width: ringSize, height: ringSize)
            .help(plan.isEpic
                  ? String(localized: "\(progress, format: .percent.precision(.fractionLength(0))) done, counting its smaller plans")
                  : String(localized: "\(progress, format: .percent.precision(.fractionLength(0))) done"))

            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                HStack(spacing: Spacing.xs) {
                    if plan.isEpic {
                        Image(systemName: "square.stack.3d.up")
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                            .accessibilityLabel("Has smaller plans")
                    }
                    Text(plan.title.isEmpty ? String(localized: "Untitled Plan") : plan.title)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                details(theme)
                if let next = plan.nextAction {
                    Label("Next: \(next.label.title)", systemImage: "arrow.right.circle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if !plan.isMinimallyComplete && plan.status != .idea {
                Image(systemName: "circle.dotted")
                    .foregroundStyle(theme.secondaryText)
                    .help("Some required sections are still empty")
                    .accessibilityLabel("Required sections still empty")
            }
        }
        .padding(.vertical, Spacing.xs / 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
    }

    private func details(_ theme: WorkspaceTheme) -> some View {
        HStack(spacing: Spacing.sm) {
            if let project = plan.project, !project.isInTrash {
                Text(project.title).lineLimit(1)
            }
            if let parent = plan.parent, !parent.isInTrash {
                Text("Part of \(parent.title)").lineLimit(1)
            }
            if plan.openTaskCount > 0 {
                Label { Text("\(plan.openTaskCount) open tasks") } icon: { Image(systemName: "checklist") }
            }
            if !plan.openIssues.isEmpty {
                Label { Text("\(plan.openIssues.count) open issues") } icon: { Image(systemName: "ant.circle") }
                    .foregroundStyle(.attention)
            }
            if let target = plan.shipTarget() {
                Text(target.title)
                    .foregroundStyle(plan.isOverdue() ? Color.danger : theme.tint)
            }
        }
        .font(.caption)
        .foregroundStyle(theme.secondaryText)
    }
}
