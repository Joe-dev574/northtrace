//
//  PlanWording.swift
//  north_trace
//
//  Phase 8, file 91: the stage colours, and the stage menu shared by the header's stage badge
//  and the toolbar's Plan menu. Taken out of Helix 1's
//  BuildPlanDetailView.swift and DevUIFoundation.swift. Changes from Helix:
//  - The stage colours (deferred here from Phase 2) come from the theme and Design: Idea and
//    Shaping quiet, Building, Hardening and Shipped the theme's tint, Paused the attention
//    colour. Helix used fixed system colours (yellow, blue, purple, green), and had a second,
//    disagreeing map elsewhere.
//  - The Next button and the target date are worded by Core (`PlanNextAction+Wording`, moved
//    there in Phase 10c so the phone shares them); Helix built "3 tasks left" in the model.
//  - The stage menu offers what the model allows, including Idea → Building for a plan that's
//    already written up, and Move to Hardening is disabled while a phase isn't done
//    (decision F46BF1A1). Ship It… always opens the "Ready to Ship?" check, which explains
//    what's missing; Helix disabled it without saying why.
//

import Core
import Design
import SwiftData
import SwiftUI

extension BuildStatus {
    func tint(_ theme: WorkspaceTheme) -> Color {
        switch self {
        case .idea, .shaping: theme.secondaryTextColor
        case .building, .hardening, .shipped: theme.tint
        case .paused: .attention
        }
    }
}

/// The stage changes the plan allows now, each one named undo step. `shipIt` opens the
/// "Ready to Ship?" check.
struct PlanStageActions: View {
    let plan: BuildPlan
    let shipIt: () -> Void

    @Environment(\.modelContext) private var context

    var body: some View {
        switch plan.status {
        case .idea:
            Button("Start Shaping") { step(String(localized: "Start Shaping")) { plan.startShaping() } }
            Button("Start Building") { step(String(localized: "Start Building")) { plan.startBuilding() } }
                .disabled(!plan.isMinimallyComplete)
        case .shaping:
            Button("Start Building") { step(String(localized: "Start Building")) { plan.startBuilding() } }
                .disabled(!plan.isMinimallyComplete)
        case .building:
            Button("Move to Hardening") { step(String(localized: "Move to Hardening")) { plan.harden() } }
                .disabled(!plan.phasesComplete)
            Button("Ship It…", action: shipIt)
            Button("Pause") { step(String(localized: "Pause Plan")) { plan.pause() } }
        case .hardening:
            Button("Ship It…", action: shipIt)
            Button("Pause") { step(String(localized: "Pause Plan")) { plan.pause() } }
        case .paused:
            Button("Resume Building") { step(String(localized: "Resume Building")) { plan.startBuilding() } }
                .disabled(!plan.isMinimallyComplete)
        case .shipped:
            Button("Reopen") { step(String(localized: "Reopen Plan")) { plan.reopen() } }
        }
        Divider()
        Text(plan.status.exitHint)
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
