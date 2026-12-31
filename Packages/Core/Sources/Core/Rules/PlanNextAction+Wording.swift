//
//  PlanNextAction+Wording.swift
//  Core
//
//  How a plan's Next step and ship date are worded (Phase 8, file 91; moved here from the Mac's
//  PlanWording.swift in Phase 10c so the iPhone and iPad say the same thing). The rules return
//  facts (`PlanNextAction.Label`, `BuildPlan.ShipTarget`); these turn them into translatable
//  words with plural forms. Helix built "3 tasks left" / "Overdue by 3d" in the model.
//

import Foundation

public nonisolated extension PlanNextAction.Label {
    /// What the Next button says after "Next:".
    var title: String {
        switch self {
        case .startShaping: String(localized: "Start Shaping", bundle: .module)
        case .startBuilding: String(localized: "Start Building", bundle: .module)
        case .resumeBuilding: String(localized: "Resume Building", bundle: .module)
        case .moveToHardening: String(localized: "Move to Hardening", bundle: .module)
        case .shipIt: String(localized: "Ship It", bundle: .module)
        case .fillIn(let section): String(localized: "Fill In \(section.displayName)", bundle: .module)
        case .criticalIssues(let count): String(localized: "\(count) critical issues", bundle: .module)
        case .highIssues(let count): String(localized: "\(count) high-severity issues", bundle: .module)
        case .openQuestions(let count): String(localized: "\(count) open questions", bundle: .module)
        case .tasksLeft(let count): String(localized: "\(count) tasks left", bundle: .module)
        case .finishHardening(let done, let total):
            String(localized: "Finish Hardening (\(done) of \(total))", bundle: .module)
        case .openIssues(let count): String(localized: "\(count) open issues", bundle: .module)
        case .writePhaseSpec(let number): String(localized: "Write the Spec for Phase \(number)", bundle: .module)
        case .startPhase(let number): String(localized: "Start Phase \(number)", bundle: .module)
        case .finishPhase(let number): String(localized: "Finish Phase \(number)", bundle: .module)
        case .completePhase(let number): String(localized: "Mark Phase \(number) Done", bundle: .module)
        }
    }
}

public nonisolated extension BuildPlan.ShipTarget {
    /// "Ships in 3 days", "Overdue by 2 days", "Ships 4 Dec 2026".
    var title: String {
        switch self {
        case .overdue(let days): String(localized: "Overdue by \(days) days", bundle: .module)
        case .today: String(localized: "Ships today", bundle: .module)
        case .tomorrow: String(localized: "Ships tomorrow", bundle: .module)
        case .inDays(let days): String(localized: "Ships in \(days) days", bundle: .module)
        case .on(let date):
            String(localized: "Ships \(date.formatted(.dateTime.day().month(.abbreviated).year()))", bundle: .module)
        }
    }
}
