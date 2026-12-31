//
//  DevHomeComponents.swift
//  north_trace
//
//  Ported from the card scaffolding and subtitles in Helix 1's Views/Dev/DevHomeView.swift
//  (Phase 8, file 97): Dev Home's card and row. Changes from Helix:
//  - Subtitles are worded by Core's `DevHomeWording` (moved there in Phase 10c so the phone
//    shares it), from Core's facts, with plural forms. Helix joined English fragments with
//    " · " and built "1 day" / "3 days" by hand.
//  - The card is Design's `cardStyle`; its count says "3 items" with plural forms, and its
//    Open All button names the list it opens for VoiceOver.
//  - Colours come from the theme and Design (Helix used fixed red, blue, green and purple).
//

import Core
import Design
import SwiftUI

/// A Dev Home card: its title and count, a button that opens the whole list, and a few rows.
struct DevHomeCard<Content: View>: View {
    let title: String
    let systemImage: String
    let tint: Color
    let count: Int
    let emptyText: String
    let theme: WorkspaceTheme
    let openAll: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack {
                Label(title, systemImage: systemImage)
                    .font(.headline)
                    .foregroundStyle(tint)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(count) items")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(theme.secondaryText)
                Button("Open All", systemImage: "arrow.up.right.square", action: openAll)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Open the whole list")
                    .accessibilityLabel(Text("Open all: \(title)"))
            }
            if count == 0 {
                Text(emptyText)
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
            } else {
                VStack(spacing: Spacing.xs) { content() }
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .cardStyle(theme)
    }
}

/// One row in a card: it opens its item.
struct DevHomeRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let theme: WorkspaceTheme
    var badge: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: systemImage)
                    .foregroundStyle(theme.secondaryText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(title.isEmpty ? String(localized: "Untitled") : title)
                        .font(.callout)
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let badge {
                    StatusBadge(badge, systemImage: "shippingbox", tint: theme.tint)
                }
            }
            .padding(.vertical, Spacing.xs / 2)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
