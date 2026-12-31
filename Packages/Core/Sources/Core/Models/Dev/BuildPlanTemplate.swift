//
//  BuildPlanTemplate.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 24). Changes from Helix:
//  - What and Why get *hints*, not content. Helix wrote its prompts ("Scope of the new feature.
//    Which surfaces…?") into the sections, so a templated plan passed the Building and Shipping
//    gate before a word was written.
//  - Applying a template is a rule here (`BuildPlan.apply(_:replacing:)`), not a private
//    function in the New Plan sheet. Switching templates replaces starter text that hasn't been
//    edited; Helix filled only empty sections, so switching kept the first template's text.
//  - Translatable text; `risks` is a plain string like the other sections.
//

import Foundation

/// A starting point for a new Build Plan.
public nonisolated enum BuildPlanTemplate: String, CaseIterable, Identifiable, Sendable {
    // Raw values are stored on the plan. Never rename them; BuildPlanTemplateTests locks them.
    case blank
    case feature
    case bugfix
    case refactor
    case spike

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .blank:    String(localized: "Blank", bundle: .module)
        case .feature:  String(localized: "Feature", bundle: .module)
        case .bugfix:   String(localized: "Bug Fix", bundle: .module)
        case .refactor: String(localized: "Refactor", bundle: .module)
        case .spike:    String(localized: "Spike", bundle: .module)
        }
    }

    /// SF Symbol for the template chip.
    public var systemImage: String {
        switch self {
        case .blank:    "doc"
        case .feature:  "sparkles"
        case .bugfix:   "ladybug"
        case .refactor: "arrow.triangle.2.circlepath"
        case .spike:    "bolt"
        }
    }

    /// A hint shown in an empty section, or `nil` to use the section's own placeholder.
    /// Only What and Why get template hints: they're questions to answer, not starter text.
    public func hint(for section: PlanSection) -> String? {
        switch (self, section) {
        case (.feature, .what):  String(localized: "Scope of the new feature. Which screens, models and data flows are involved?", bundle: .module)
        case (.feature, .why):   String(localized: "The problem this solves for people. What breaks if we skip it?", bundle: .module)
        case (.bugfix, .what):   String(localized: "The specific bug, how to reproduce it, and how you'll fix it.", bundle: .module)
        case (.bugfix, .why):    String(localized: "The impact: data loss, a crash, a blocked workflow? How serious, and who's affected?", bundle: .module)
        case (.refactor, .what): String(localized: "Which module or pattern is changing, and what the new shape looks like.", bundle: .module)
        case (.refactor, .why):  String(localized: "Why the current shape is a problem: speed, coupling, upkeep, or blocking future work.", bundle: .module)
        case (.spike, .what):    String(localized: "The question being answered. This produces learning, not a shipped feature.", bundle: .module)
        case (.spike, .why):     String(localized: "Why this needs investigating before committing to a plan. What does guessing wrong cost?", bundle: .module)
        default:                 nil
        }
    }

    /// Starter text written into a section when the template is applied ("" for none).
    /// Never What or Why, so a templated plan still has to be written up before building.
    public func starterText(for section: PlanSection) -> String {
        switch (self, section) {
        case (.feature, .openQuestions):  String(localized: "- Data migration considerations?\n- Backwards compatibility?\n- Edge cases?", bundle: .module)
        case (.feature, .doneWhen):       String(localized: "- Usable end to end.\n- Tests cover the main path.\n- No known regressions.", bundle: .module)
        case (.feature, .risks):          String(localized: "- Feature creep\n- Interactions with existing code", bundle: .module)
        case (.bugfix, .openQuestions):   String(localized: "- Any other affected code paths?\n- Do we need a migration or a hotfix?", bundle: .module)
        case (.bugfix, .doneWhen):        String(localized: "- Root cause found and fixed.\n- Regression test added.\n- No related issues open.", bundle: .module)
        case (.bugfix, .risks):           String(localized: "- The fix introduces a new bug\n- Related symptoms not addressed", bundle: .module)
        case (.refactor, .openQuestions): String(localized: "- Risk of breaking changes?\n- Gaps in test coverage?\n- Rollout plan?", bundle: .module)
        case (.refactor, .doneWhen):      String(localized: "- The new shape is in place.\n- Callers moved over.\n- Old code removed.", bundle: .module)
        case (.refactor, .risks):         String(localized: "- A missed caller\n- Behaviour drifting\n- Hard to roll back", bundle: .module)
        case (.spike, .openQuestions):    String(localized: "- Which questions must be answered to unblock the next plan?", bundle: .module)
        case (.spike, .doneWhen):         String(localized: "- A decision (or a new plan) is written up.\n- Learnings captured; prototype code discarded or promoted.", bundle: .module)
        case (.spike, .risks):            String(localized: "- Prototype code reaching production by accident", bundle: .module)
        default:                          ""
        }
    }
}

extension BuildPlan {

    /// The template the plan was started from (its hints stay with it).
    public var template: BuildPlanTemplate {
        BuildPlanTemplate(rawValue: templateRawValue) ?? .blank
    }

    /// Applies `template`: records it, and fills each starter section that is empty or still
    /// holds the unedited starter text of `previous`. Anything the person typed is kept.
    public func apply(_ template: BuildPlanTemplate, replacing previous: BuildPlanTemplate? = nil) {
        for section in [PlanSection.openQuestions, .doneWhen, .risks] {
            let current = text(of: section).trimmingCharacters(in: .whitespacesAndNewlines)
            let previousStarter = previous?.starterText(for: section) ?? ""
            guard current.isEmpty || (!previousStarter.isEmpty && current == previousStarter) else { continue }
            setText(template.starterText(for: section), for: section)
        }
        templateRawValue = template.rawValue
        touch()
    }

    /// The hint for an empty section: the template's, or the section's own placeholder.
    public func placeholder(for section: PlanSection) -> String {
        template.hint(for: section) ?? section.placeholder
    }

    func setText(_ value: String, for section: PlanSection) {
        switch section {
        case .context:       context = value
        case .what:          what = value
        case .why:           why = value
        case .openQuestions: openQuestions = value
        case .doneWhen:      doneWhen = value
        case .risks:         risks = value
        }
    }
}
