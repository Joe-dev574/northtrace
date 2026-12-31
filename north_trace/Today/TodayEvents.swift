//
//  TodayEvents.swift
//  north_trace
//
//  Today's events on the Today screen (Phase 10d, from the events list in Helix 1's
//  TodayHubView.swift): each with its time and calendar colour, read from every calendar.
//  Shown only when Calendar is on on this Mac; Helix asked for Calendar access whenever Today
//  opened. "Open Calendar" goes to the Calendar section.
//

import Core
import Design
import EventKit
import SwiftUI

struct TodayEvents: View {
    let events: [EKEvent]
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if events.isEmpty {
                Text("Nothing on your calendar today.")
                    .foregroundStyle(theme.secondaryText)
            }
            ForEach(events, id: \.listID) { event in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(event.color)
                        .frame(width: 3, height: 16)
                        .accessibilityHidden(true)
                    Text(event.isAllDay ? String(localized: "All-day")
                                        : event.startDate.formatted(date: .omitted, time: .shortened))
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(theme.secondaryText)
                        .frame(minWidth: 64, alignment: .leading)
                    Text(event.title ?? "")
                        .foregroundStyle(theme.primaryText)
                        .lineLimit(2)
                }
                .accessibilityElement(children: .combine)
            }
            Button("Open Calendar", systemImage: "calendar.badge.clock") { router.select(.calendar) }
                .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .cardStyle(theme)
    }
}
