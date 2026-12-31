//
//  DevGlanceScreen.swift
//  north_trace_iOS
//
//  Dev at a Glance on iPhone and iPad (Phase 10c, "Dev on the go"): the Mac's Dev Home in
//  short, read-only. What needs attention (App Review rejections, urgent issues, overdue and
//  ready-to-ship plans), the plans being built with their Next step, and the releases under
//  way with their App Review status. The lists and words are Core's (`DevAttentionItem`,
//  `DevHome`, `DevHomeWording`), the same as Dev Home's, so the phone and the Mac agree. New
//  issues come from the phone as Issue captures; everything else changes on the Mac.
//

import Core
import Design
import SwiftData
import SwiftUI

struct DevGlanceScreen: View {
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil }) private var issues: [IssueLog]
    @Query(filter: #Predicate<Release> { $0.deletedAt == nil }) private var releases: [Release]
    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }) private var decisions: [Decision]

    var body: some View {
        let attention = DevAttentionItem.items(plans: plans, issues: issues, releases: releases)
        let active = DevHome.activePlans(plans)
        let inProgress = DevHome.releasesInProgress(releases)
        let openIssues = DevHome.openIssues(issues)
        List {
            if DevHome.isEmpty(plans: plans, issues: issues, decisions: decisions, releases: releases) {
                ContentUnavailableView {
                    Label("No Dev Items Yet", systemImage: "hammer")
                } description: {
                    Text("Build plans, issues, decisions and releases made on your Mac show up here. The Dev tools are optional.")
                }
            } else {
                Section("Needs Attention") {
                    if attention.isEmpty {
                        Text("All clear: no rejections, urgent issues or overdue dates.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(attention) { item in
                        AttentionLink(item: item)
                    }
                }
                if !active.isEmpty {
                    Section("Active Plans") {
                        ForEach(active) { PlanLink(plan: $0) }
                    }
                }
                if !inProgress.isEmpty {
                    Section("Releases") {
                        ForEach(inProgress) { release in
                            NavigationLink(value: ReadTarget.release(release)) {
                                ReaderRow(title: DevHomeWording.releaseName(release),
                                          subtitle: DevHomeWording.release(release),
                                          systemImage: release.status.systemImage)
                            }
                        }
                    }
                }
                if !openIssues.isEmpty {
                    Section("Open Issues") {
                        ForEach(openIssues.prefix(10)) { IssueLink(issue: $0) }
                    }
                }
            }
        }
        .navigationTitle("Dev at a Glance")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A Needs Attention row, opening the plan, issue or release it's about.
private struct AttentionLink: View {
    let item: DevAttentionItem

    var body: some View {
        NavigationLink(value: target) {
            ReaderRow(title: item.name.isEmpty ? String(localized: "Untitled") : item.name,
                      subtitle: DevHomeWording.attention(item.detail),
                      systemImage: item.reason.systemImage)
        }
    }

    private var target: ReadTarget {
        switch item.target {
        case .plan(let plan): .plan(plan)
        case .issue(let issue): .issue(issue)
        case .release(let release): .release(release)
        }
    }
}
