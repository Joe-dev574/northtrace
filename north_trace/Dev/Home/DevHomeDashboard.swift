//
//  DevHomeDashboard.swift
//  north_trace
//
//  Ported from the dashboard in Helix 1's Views/Dev/DevHomeView.swift (Phase 8, file 97): the
//  idea → App Store flow at a glance. The plan pipeline, what needs attention, active plans,
//  releases in progress and recently released, learnings, open issues, decisions and tech
//  debt. The lists are Core's (`DevPipeline`, `DevAttentionItem`, `DevHome`, `TechDebt`, all
//  tested). Changes from Helix:
//  - A pipeline stage opens Build Plans showing that stage only (`PlanList.stageFilterKey`),
//    with the chip to show all, as in Helix.
//  - Rows open their item in its own section (`router.open`); Open All selects the list.
//  - Nothing trashed is counted; "Recent Decisions" became Decisions in Effect.
//  - Tech debt's age strip (under a week, one to four weeks, older) uses the theme's tint,
//    the attention and the danger colours, and says its counts in words for VoiceOver.
//

import Core
import Design
import SwiftData
import SwiftUI

struct DevHomeDashboard: View {
    let plans: [BuildPlan]
    let issues: [IssueLog]
    let decisions: [Decision]
    let releases: [Release]
    let tasks: [DevTask]
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router
    @AppStorage(PlanList.stageFilterKey) private var planStageFilter = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                pipeline
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: Spacing.md)],
                          alignment: .leading, spacing: Spacing.md) {
                    attentionCard
                    activePlansCard
                    releasesCard
                    recentlyReleasedCard
                    learningsCard
                    issuesCard
                    decisionsCard
                    techDebtCard
                }
            }
            .padding(Spacing.lg)
        }
    }

    // MARK: - Pipeline

    private var pipeline: some View {
        let counts = DevPipeline.counts(plans: plans)
        return HStack(spacing: 0) {
            ForEach(Array(counts.enumerated()), id: \.element.stage) { index, entry in
                if index > 0 {
                    Image(systemName: "chevron.compact.right")
                        .foregroundStyle(theme.tertiaryText)
                        .accessibilityHidden(true)
                }
                Button {
                    planStageFilter = entry.stage.rawValue
                    router.select(.plans)
                } label: {
                    VStack(spacing: Spacing.xs) {
                        Text(entry.count, format: .number)
                            .font(.title2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(entry.count > 0 ? entry.stage.tint(theme) : theme.secondaryTextColor)
                        Label(entry.stage == .shipped
                              ? String(localized: "Shipped, last \(DevPipeline.shippedWindowDays) days")
                              : entry.stage.displayName,
                              systemImage: entry.stage.systemImage)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.sm)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Show \(entry.stage.displayName) plans")
                .accessibilityLabel(Text("\(entry.stage.displayName): \(entry.count) plans"))
            }
        }
        .padding(.horizontal, Spacing.sm)
        .cardStyle(theme)
    }

    // MARK: - Cards

    private var attentionCard: some View {
        let items = DevAttentionItem.items(plans: plans, issues: issues, releases: releases)
        return DevHomeCard(title: String(localized: "Needs Attention"), systemImage: "exclamationmark.bubble",
                           tint: .danger, count: items.count,
                           emptyText: String(localized: "All clear: no rejections, urgent issues or overdue dates."),
                           theme: theme, openAll: { router.select(.issues) }) {
            ForEach(items) { item in
                DevHomeRow(title: item.name, subtitle: DevHomeWording.attention(item.detail),
                           systemImage: item.reason.systemImage, theme: theme) {
                    switch item.target {
                    case .plan(let plan): router.open(.plan(plan.id))
                    case .issue(let issue): router.open(.issue(issue.id))
                    case .release(let release): router.open(.release(release.id))
                    }
                }
            }
        }
    }

    private var activePlansCard: some View {
        let active = DevHome.activePlans(plans)
        return DevHomeCard(title: String(localized: "Active Plans"), systemImage: "doc.text.below.ecg",
                           tint: theme.tint, count: active.count,
                           emptyText: String(localized: "No plans are being built or hardened."),
                           theme: theme, openAll: { router.select(.plans) }) {
            ForEach(active.prefix(6)) { plan in
                DevHomeRow(title: plan.title, subtitle: DevHomeWording.plan(plan), systemImage: plan.status.systemImage,
                           theme: theme, badge: plan.nextAction?.kind == .shipIt ? String(localized: "Ready to ship") : nil) {
                    router.open(.plan(plan.id))
                }
            }
        }
    }

    private var releasesCard: some View {
        let inProgress = DevHome.releasesInProgress(releases)
        return DevHomeCard(title: String(localized: "Releases in Progress"), systemImage: "shippingbox",
                           tint: theme.tint, count: inProgress.count,
                           emptyText: String(localized: "No releases in progress. Start one with ⇧⌘R in Releases."),
                           theme: theme, openAll: { router.select(.releases) }) {
            ForEach(inProgress.prefix(6)) { release in
                DevHomeRow(title: DevHomeWording.releaseName(release), subtitle: DevHomeWording.release(release),
                           systemImage: release.status.systemImage, theme: theme) {
                    router.open(.release(release.id))
                }
            }
        }
    }

    private var recentlyReleasedCard: some View {
        let released = DevHome.recentlyReleased(releases)
        return DevHomeCard(title: String(localized: "Recently Released"), systemImage: "checkmark.seal",
                           tint: theme.tint, count: released.count,
                           emptyText: String(localized: "Versions you mark released show up here with their What's New."),
                           theme: theme, openAll: { router.select(.releases) }) {
            ForEach(released.prefix(4)) { release in
                DevHomeRow(title: DevHomeWording.releaseName(release),
                           subtitle: DevHomeWording.join([
                               release.releasedAt.map { $0.formatted(.dateTime.day().month(.abbreviated).year()) } ?? "",
                               release.whatsNewHeadline ?? "",
                           ]),
                           systemImage: "checkmark.seal.fill", theme: theme) {
                    router.open(.release(release.id))
                }
            }
        }
    }

    private var learningsCard: some View {
        let withLearnings = DevHome.plansWithLearnings(plans)
        return DevHomeCard(title: String(localized: "Recent Learnings"), systemImage: "lightbulb",
                           tint: theme.tint, count: withLearnings.count,
                           emptyText: String(localized: "What you write under a plan's Learnings shows up here."),
                           theme: theme, openAll: { router.select(.plans) }) {
            ForEach(withLearnings.prefix(4)) { plan in
                DevHomeRow(title: plan.title,
                           subtitle: plan.learnings.trimmingCharacters(in: .whitespacesAndNewlines),
                           systemImage: plan.status.systemImage, theme: theme) {
                    router.open(.plan(plan.id))
                }
            }
        }
    }

    private var issuesCard: some View {
        let open = DevHome.openIssues(issues)
        return DevHomeCard(title: String(localized: "Open Issues"), systemImage: "ant.circle",
                           tint: .danger, count: open.count, emptyText: String(localized: "No open issues."),
                           theme: theme, openAll: { router.select(.issues) }) {
            ForEach(open.prefix(6)) { issue in
                DevHomeRow(title: issue.title,
                           subtitle: DevHomeWording.join([issue.severity.displayName, issue.status.displayName,
                                                          String(localized: "open \(issue.daysOpen()) days")]),
                           systemImage: issue.isTechDebt ? "exclamationmark.triangle" : "ant.circle", theme: theme) {
                    router.open(.issue(issue.id))
                }
            }
        }
    }

    private var decisionsCard: some View {
        let inEffect = DevHome.decisionsInEffect(decisions)
        return DevHomeCard(title: String(localized: "Decisions in Effect"), systemImage: "bookmark.circle",
                           tint: .attention, count: inEffect.count,
                           emptyText: String(localized: "No decisions recorded. Record one with ⇧⌘D."),
                           theme: theme, openAll: { router.select(.decisions) }) {
            ForEach(inEffect.prefix(5)) { decision in
                DevHomeRow(title: decision.title,
                           subtitle: decision.decidedAt.formatted(.dateTime.day().month(.abbreviated).year()),
                           systemImage: "bookmark.circle", theme: theme) {
                    router.open(.decision(decision.id))
                }
            }
        }
    }

    private var techDebtCard: some View {
        let debt = TechDebt.items(issues: issues, tasks: tasks)
        let ages = DevHome.debtAges(debt)
        return DevHomeCard(title: String(localized: "Tech Debt"), systemImage: "exclamationmark.triangle",
                           tint: .attention, count: debt.count, emptyText: String(localized: "No debt flagged."),
                           theme: theme, openAll: { router.select(.techDebt) }) {
            HStack(spacing: Spacing.sm) {
                ageChip(ages.fresh, Text("new"), theme.tint)
                ageChip(ages.aging, Text("aging"), .attention)
                ageChip(ages.stale, Text("stale"), .danger)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(ages.fresh) new, \(ages.aging) aging, \(ages.stale) stale"))
            .help("New: under \(DevHome.freshDays) days. Aging: under \(DevHome.staleDays) days. Stale: older.")
            ForEach(Array(debt.prefix(6).enumerated()), id: \.element.id) { _, item in
                DevHomeRow(title: item.title,
                           subtitle: DevHomeWording.join([item.debtKind.displayName,
                                                          String(localized: "open \(item.daysOpen()) days")]),
                           systemImage: item.debtKind.systemImage, theme: theme) {
                    if let issue = item as? IssueLog {
                        router.open(.issue(issue.id))
                    } else if let plan = (item as? DevTask)?.buildPlan {
                        router.open(.plan(plan.id))
                    }
                }
            }
        }
    }

    private func ageChip(_ count: Int, _ label: Text, _ tint: Color) -> some View {
        HStack(spacing: Spacing.xs) {
            Text(count, format: .number).monospacedDigit().fontWeight(.semibold)
            label
        }
        .font(.caption)
        .foregroundStyle(count > 0 ? tint : theme.secondaryTextColor)
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs / 2)
        .background(Capsule().fill(tint.opacity(count > 0 ? 0.12 : 0.05)))
    }
}
