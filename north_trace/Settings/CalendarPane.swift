//
//  CalendarPane.swift
//  north_trace
//
//  Settings ▸ Calendar (Phase 10d): the switch for Apple Calendar on this Mac, with what it's
//  doing, built like Settings ▸ Reminders. Helix had no switch: it asked for access the first
//  time its Calendar screen opened and showed only whether access was granted.
//

import AppKit
import SwiftUI

struct CalendarPane: View {
    let calendar: CalendarSync

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { calendar.isOn }, set: { on in Task { await calendar.setOn(on) } })) {
                    Text("Use Calendar on this Mac")
                    Text("Your events appear in NorthTrace's Calendar and Today. Tasks you add to Calendar appear in a calendar called “\(CalendarSync.calendarTitle)”, and stay in step with it.")
                }
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(statusTitle)
                        if let detail = statusDetail {
                            Text(detail).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: statusIcon).foregroundStyle(.secondary)
                }
                if calendar.status == .denied {
                    Button("Open System Settings", systemImage: "gear", action: openPrivacySettings)
                }
                if calendar.status == .on {
                    Button("Sync Now", systemImage: "arrow.triangle.2.circlepath") { calendar.scheduleSync() }
                }
            } header: {
                Text("Apple Calendar")
            } footer: {
                Text("To add a task, open it and turn on Add to Calendar; it needs a due date. NorthTrace never changes your other calendars.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var statusTitle: String {
        switch calendar.status {
        case .off: String(localized: "Off on this Mac")
        case .askingForAccess: String(localized: "Asking for access to Calendar…")
        case .denied: String(localized: "NorthTrace isn't allowed to use Calendar")
        case .unavailable: String(localized: "Calendar didn't answer")
        case .on: String(localized: "On")
        }
    }

    private var statusDetail: String? {
        switch calendar.status {
        case .denied:
            String(localized: "Allow NorthTrace under Privacy & Security ▸ Calendars in System Settings, then turn this on again.")
        case .unavailable:
            String(localized: "Try turning it off and on again. If it still doesn't answer, restart your Mac.")
        case .on:
            calendar.lastSynced.map { String(localized: "Last synced \($0.formatted(.relative(presentation: .named)))") }
        case .off, .askingForAccess:
            nil
        }
    }

    private var statusIcon: String {
        switch calendar.status {
        case .on: "checkmark.circle"
        case .off: "circle.slash"
        case .askingForAccess: "hourglass"
        case .denied, .unavailable: "exclamationmark.triangle"
        }
    }

    private func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }
}
