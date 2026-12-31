//
//  TodayComponents.swift
//  north_trace
//
//  Phase 7, file 85 (split from Helix 1's TodayHubView.swift): the small pieces the Today
//  screen repeats: section titles, cards, count tiles and summary chips. Changes from Helix:
//  - Text uses the system text styles (Helix used 36-, 30- and 26-point fixed sizes), so it
//    grows with Dynamic Type; counts use monospaced digits.
//  - Cards are Design's `cardStyle` with the token radius and the theme's stroke (Helix drew
//    each card's rectangle and 0.5-point stroke itself, at three different radii).
//  - Tiles are buttons with a label VoiceOver reads as one sentence ("Overdue, 3").
//

import Core
import Design
import SwiftUI

/// A section's title and an optional line under it.
struct TodaySectionTitle: View {
    let title: Text
    var subtitle: Text?
    let theme: WorkspaceTheme

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs / 2) {
            title.font(.subheading.weight(.semibold)).foregroundStyle(theme.primaryText)
            subtitle?.font(.caption).foregroundStyle(theme.secondaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The standard Today card: padded, full width, in the theme's card style.
struct TodayCard<Content: View>: View {
    let theme: WorkspaceTheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(theme)
    }
}

/// A count that opens its list: "OVERDUE 3".
struct TodayMetricTile: View {
    let title: String
    let value: Int
    let systemImage: String
    let tint: Color
    let theme: WorkspaceTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Label(title, systemImage: systemImage)
                    .labelStyle(TintedIconLabelStyle(tint: tint))
                    .sectionHeaderStyle(theme)
                Text(value, format: .number)
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(theme.primaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm + Spacing.xs)
            .cardStyle(theme)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title), \(value)"))
        .accessibilityAddTraits(.isButton)
    }
}

/// A small coloured count under the greeting: "3 overdue".
struct TodaySummaryChip: View {
    let text: Text
    let systemImage: String
    let tint: Color

    var body: some View {
        Label { text } icon: { Image(systemName: systemImage) }
            .font(.caption.monospacedDigit())
            .foregroundStyle(tint)
            .padding(.horizontal, Spacing.sm + Spacing.xs / 2)
            .padding(.vertical, Spacing.xs)
            .background(Capsule().fill(tint.opacity(0.10)))
    }
}

/// A label whose icon takes the tint while the title keeps the surrounding style.
private struct TintedIconLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.xs + Spacing.xs / 2) {
            configuration.icon.foregroundStyle(tint)
            configuration.title
        }
    }
}
