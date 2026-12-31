//
//  HardeningCheck.swift
//  Core
//
//  Phase 2, file 32 (new). Helix recognised its hardening checklist tasks by matching their
//  titles against the English checklist text, so renaming one dropped it from the progress, a
//  task someone wrote called "Contrast check" counted, and a translated checklist would stop
//  matching after a language change. Each checklist task now carries a stable key; its title
//  is free to change. Checklists by tech stack are a Phase 8 task.
//

import Foundation

/// One item of the "is it really done?" pass added when a plan enters Hardening.
public nonisolated enum HardeningCheck: String, CaseIterable, Identifiable, Sendable {
    // Raw values are stored on DevTask. Never rename them; HardeningCheckTests locks them.
    case allTestsPass
    case voiceOver
    case dynamicType
    case contrast
    case themes
    case performance
    case noUrgentIssues

    public var id: String { rawValue }

    /// The task title the check starts with.
    public var displayName: String {
        switch self {
        case .allTestsPass:   String(localized: "All tests pass", bundle: .module)
        case .voiceOver:      String(localized: "VoiceOver pass", bundle: .module)
        case .dynamicType:    String(localized: "Dynamic Type at accessibility sizes", bundle: .module)
        case .contrast:       String(localized: "Contrast check", bundle: .module)
        case .themes:         String(localized: "Light + dark in 2–3 themes", bundle: .module)
        case .performance:    String(localized: "Performance check (Instruments)", bundle: .module)
        case .noUrgentIssues: String(localized: "No open Critical/High issues", bundle: .module)
        }
    }
}
