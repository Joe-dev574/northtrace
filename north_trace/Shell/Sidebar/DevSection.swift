//
//  DevSection.swift
//  north_trace
//
//  Split from Helix 1's SidebarView.swift (Phase 4, file 53): the Dev module's rows. The
//  section folds away for people who don't build software (the Dev module is optional).
//  Changes from Helix:
//  - Counts come from `DevBadges` (Core, tested); Tech Debt uses the Tech Debt list's own rule.
//  - Rows are the one `SidebarRow`. Helix's `DevSidebarRow` drew a coloured chip per row with
//    hard-coded colours (purple, blue, red, brown, green) and an 11 pt icon.
//  - "Decision Log" is Decisions, the name the section has everywhere else.
//

import Core
import SwiftData
import SwiftUI

struct DevSection: View {
    @Query private var plans: [BuildPlan]
    @Query private var issues: [IssueLog]
    @Query private var decisions: [Decision]
    @Query private var releases: [Release]
    @Query private var devTasks: [DevTask]

    @AppStorage("sidebar.devExpanded") private var isExpanded = true

    var body: some View {
        let badges = DevBadges(
            plans: plans.filter(\.isLive),
            issues: issues.filter(\.isLive),
            decisions: decisions.filter(\.isLive),
            releases: releases.filter(\.isLive),
            devTasks: devTasks.filter(\.isLive)
        )
        Section("Dev", isExpanded: $isExpanded) {
            ForEach([SidebarSection.devHome, .plans, .issues, .decisions, .techDebt, .releases], id: \.self) { section in
                SidebarRow(section, badge: badges[section] ?? 0)
            }
        }
    }
}
