//
//  PlanSection.swift
//  Core
//
//  Ported from Helix 1's BuildPlan.swift (Phase 2, file 23, split out). Changes from Helix:
//  - One list of required sections (What, Why, Done when). Helix's `isRequired` also counted
//    Open questions while its Building/Shipping gate didn't, so a Building plan could still
//    show "Missing: Open questions".
//  - Stored keys are stable names; the labels and hints are translatable (Helix used the
//    English labels as raw values).
//

import Foundation

/// A section of a Build Plan document, in the order the plan screen shows them.
public nonisolated enum PlanSection: String, CaseIterable, Identifiable, Sendable {
    case context
    case what
    case why
    case openQuestions
    case doneWhen
    case risks

    public var id: String { rawValue }

    /// The sections a plan needs before it can start building or ship.
    public static let required: [PlanSection] = [.what, .why, .doneWhen]

    public var isRequired: Bool { PlanSection.required.contains(self) }

    public var displayName: String {
        switch self {
        case .context:       String(localized: "Context", bundle: .module)
        case .what:          String(localized: "What I'm building", bundle: .module)
        case .why:           String(localized: "Why", bundle: .module)
        case .openQuestions: String(localized: "Open questions", bundle: .module)
        case .doneWhen:      String(localized: "Done when", bundle: .module)
        case .risks:         String(localized: "Risks", bundle: .module)
        }
    }

    /// Hint shown in the editor while the section is empty.
    public var placeholder: String {
        switch self {
        case .context:
            String(localized: "Tech stack, framework, relevant file paths, existing patterns to follow…", bundle: .module)
        case .what:
            String(localized: "Describe the scope in plain language. What will exist that doesn't exist today?", bundle: .module)
        case .why:
            String(localized: "What problem does this solve? What breaks if you skip it?", bundle: .module)
        case .openQuestions:
            String(localized: "What don't you know yet? What needs a decision before you can proceed?", bundle: .module)
        case .doneWhen:
            String(localized: "What does shipped actually mean? Be specific enough that you'll know when you're done.", bundle: .module)
        case .risks:
            String(localized: "Known trade-offs, assumptions, or things that could derail this.", bundle: .module)
        }
    }
}
