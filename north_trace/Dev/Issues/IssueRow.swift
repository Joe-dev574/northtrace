//
//  IssueRow.swift
//  north_trace
//
//  Ported from Helix 1's IssueRow.swift (filed under Views/Calendar) for Phase 8, file 88:
//  one issue in the issue list, and the colours for its severity and status (Core holds no
//  colours). Changes from Helix:
//  - The age is "Open 5 days" from `daysOpen` with plural forms; Helix's English
//    `ageDescription` read "1 weeks".
//  - Colours are Design's (`danger`, `attention`) and the theme's; Helix hard-coded red,
//    orange, yellow and green.
//  - The severity letter stays beside the colour, and VoiceOver reads the row as one sentence.
//

import Core
import Design
import SwiftUI

extension IssueSeverity {
    func tint(_ theme: WorkspaceTheme) -> Color {
        switch self {
        case .critical: .danger
        case .high: .attention
        case .medium: theme.tint
        case .low: theme.secondaryTextColor
        }
    }
}

extension IssueStatus {
    func tint(_ theme: WorkspaceTheme) -> Color {
        switch self {
        case .open: .danger
        case .investigating: .attention
        case .resolved: theme.tint
        }
    }
}

struct IssueRow: View {
    let issue: IssueLog

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        // A row can redraw after a purge removed its issue, before the list drops it.
        if issue.isLive {
            HStack(spacing: Spacing.sm) {
                Image(systemName: issue.status.systemImage)
                    .foregroundStyle(issue.status.tint(theme))
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title)
                        .lineLimit(2)
                    HStack(spacing: Spacing.sm) {
                        Text("Open \(issue.daysOpen()) days")
                        if let plan = issue.plan, !plan.isInTrash {
                            Label(plan.title, systemImage: "doc.text").lineLimit(1)
                        }
                        if issue.isTechDebt {
                            Label("Tech Debt", systemImage: "exclamationmark.triangle").labelStyle(.iconOnly)
                                .foregroundStyle(.attention)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
                }
                Spacer(minLength: Spacing.xs)
                Text(issue.severity.letter)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(issue.severity.tint(theme))
                    .padding(.horizontal, Spacing.xs + Spacing.xs / 2)
                    .padding(.vertical, Spacing.xs / 2)
                    .background(issue.severity.tint(theme).opacity(0.15), in: Capsule())
                    .help(issue.severity.displayName)
            }
            .padding(.vertical, Spacing.xs / 2)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text("\(issue.title), \(issue.status.displayName), \(issue.severity.displayName)"))
        }
    }
}
