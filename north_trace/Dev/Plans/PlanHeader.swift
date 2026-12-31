//
//  PlanHeader.swift
//  north_trace
//
//  Ported from the header of Helix 1's Views/Dev/BuildPlanDetailView.swift (Phase 8, file 91):
//  the plan's title, its stage, the one Next button (decision C68F0C05), its project, what's
//  missing, its dates and its links to the outside world. Changes from Helix:
//  - Every edit goes through the model (`rename`, `assign(to:)`, `setTargetShipDate`,
//    `setReference`), and the menus are named undo steps.
//  - The Next button lives here, not in the toolbar, because its words change with the plan
//    and toolbars are fixed per screen (as in Helix). It also starts and finishes phases.
//  - Dates and counts are worded from Core's facts, with plural forms.
//  - The target date is turned on with a toggle; Helix showed a half-faded date picker that
//    set a date a week ahead when it was merely clicked.
//  - Only web addresses get an Open button (Helix opened anything `URL(string:)` accepted).
//

import Core
import Design
import SwiftData
import SwiftUI

struct PlanHeader: View {
    let plan: BuildPlan
    let theme: WorkspaceTheme
    /// Scrolls the screen to a place on it.
    let go: (PlanNextAction.Place) -> Void
    let shipIt: () -> Void

    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]

    var body: some View {
        Section {
            TextField("Title", text: Binding(get: { plan.title }, set: { plan.rename(to: $0) }),
                      prompt: Text("Untitled Plan"), axis: .vertical)
                .font(.title2.weight(.semibold))
                .textFieldStyle(.plain)

            HStack(spacing: Spacing.md) {
                Menu {
                    PlanStageActions(plan: plan, shipIt: shipIt)
                } label: {
                    StatusBadge(plan.status.displayName, systemImage: plan.status.systemImage,
                                tint: plan.status.tint(theme))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Change the plan's stage")
                nextButton
                Spacer()
                projectMenu
            }

            Text(plan.status.exitHint)
                .font(.callout)
                .foregroundStyle(theme.secondaryText)

            if !plan.missingRequiredSections.isEmpty && plan.status != .idea {
                missing
            }

            dates
        }
    }

    // MARK: - Next

    @ViewBuilder
    private var nextButton: some View {
        if let next = plan.nextAction {
            let moves = next.isStageChange || next.kind == .shipIt
            Button {
                switch next.kind {
                case .shipIt: shipIt()
                case .go(let place): go(place)
                case .change: plan.performStageChange(next, undoManager: context.undoManager)
                }
            } label: {
                Label("Next: \(next.label.title)", systemImage: moves ? "arrow.right.circle.fill" : "arrow.down.circle")
            }
            .buttonStyle(.borderedProminent)
            .tint(plan.status.tint(theme))
            .controlSize(.small)
            .help(moves ? plan.status.exitHint : String(localized: "Go to it on this page"))
        }
    }

    // MARK: - Missing sections

    /// "Missing: What, Why", each name a link to its section.
    private var missing: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.attention)
                .accessibilityHidden(true)
            Text("Missing:")
                .fontWeight(.medium)
            ForEach(plan.missingRequiredSections) { section in
                Button(section.displayName) { go(.section(section)) }
                    .buttonStyle(.link)
                    .help("Go to \(section.displayName)")
            }
            Spacer(minLength: 0)
        }
        .font(.callout)
        .accessibilityElement(children: .contain)
    }

    // MARK: - Dates

    private var dates: some View {
        HStack(spacing: Spacing.md) {
            Text("Created \(plan.createdAt, format: .dateTime.day().month(.abbreviated).year())")
            if let shipped = plan.shippedAt {
                Text("Shipped \(shipped, format: .dateTime.day().month(.abbreviated).year())")
            }
            if let days = plan.buildDays {
                Text("Built in \(days) days")
            }
            if let target = plan.shipTarget() {
                Text(target.title)
                    .foregroundStyle(plan.isOverdue() ? Color.danger : theme.tint)
            }
            Spacer(minLength: 0)
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(theme.secondaryText)
    }

    // MARK: - Project

    private var projectMenu: some View {
        Menu {
            Button("No Project", systemImage: "xmark.circle") {
                step(String(localized: "Move to Project")) { plan.assign(to: nil) }
            }
            Divider()
            if projects.isEmpty {
                Text("No projects yet. Add one in the sidebar.")
            }
            ForEach(projects) { project in
                Button(project.title) {
                    step(String(localized: "Move to Project")) { plan.assign(to: project) }
                }
            }
        } label: {
            Label(plan.project.map(\.title) ?? String(localized: "Add to Project"), systemImage: "square.stack.3d.up")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(plan.project == nil ? "Put this plan in a project" : "Change the plan's project")
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}

/// The plan's target ship date and its commit, pull request and ticket.
struct PlanReferencesSection: View {
    let plan: BuildPlan
    let theme: WorkspaceTheme

    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section("Target and References") {
            Toggle("Target Ship Date", isOn: Binding(get: { plan.targetShipDate != nil }, set: { on in
                let week = Calendar.current.date(byAdding: .day, value: 7, to: .now)
                UndoStep.perform(String(localized: "Change Target Date"), undoManager: context.undoManager) {
                    plan.setTargetShipDate(on ? week : nil)
                }
            }))
            if let target = plan.targetShipDate {
                DatePicker("Ship By", selection: Binding(get: { target }, set: { plan.setTargetShipDate($0) }),
                           displayedComponents: .date)
            }
            reference(.commit, "Commit", prompt: "a1b2c3d", systemImage: "chevron.left.forwardslash.chevron.right")
            reference(.pullRequest, "Pull Request", prompt: "https://", systemImage: "arrow.triangle.pull")
            reference(.ticket, "Ticket", prompt: "https://", systemImage: "ticket")
        }
    }

    private func reference(_ kind: BuildPlan.Reference, _ title: LocalizedStringKey, prompt: String,
                           systemImage: String) -> some View {
        HStack {
            TextField(text: Binding(get: { plan.reference(kind) ?? "" }, set: { plan.setReference(kind, to: $0) }),
                      prompt: Text(verbatim: prompt)) {
                Label(title, systemImage: systemImage)
            }
            if let url = plan.referenceURL(kind) {
                Button("Open", systemImage: "arrow.up.right.square") { openURL(url) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Open \(url.absoluteString)")
            }
        }
    }
}
