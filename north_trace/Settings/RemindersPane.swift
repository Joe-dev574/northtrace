//
//  RemindersPane.swift
//  north_trace
//
//  Ported from the Integrations pane of Helix 1's Views/Settings/SettingsSheet.swift (Phase 10,
//  file 108): Settings ▸ Reminders, the switch for Reminders sync on this Mac (file 77,
//  decision 9B6D0BA6) with what it's doing. It replaces the debug-only File ▸ Sync with
//  Reminders. Changes from Helix:
//  - A real switch, off until it's turned on on each Mac. Helix showed only whether access was
//    granted ("Connected" / "Not Authorized") and synced every list.
//  - Turning it on warns first, as the debug command did: Helix reads every Reminders list, so
//    while Helix's own sync is on it copies NorthTrace's reminders into Helix.
//  - What it's doing comes from `RemindersSync.status`, with the last sync and Sync Now; when
//    access was refused, a button opens the right place in System Settings.
//  Calendar has its own tab (CalendarPane, Phase 10d, decision 82EE471E).
//

import AppKit
import SwiftUI

struct RemindersPane: View {
    let reminders: RemindersSync

    @State private var confirmsOn = false

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { reminders.isOn }, set: { on in
                    if on { confirmsOn = true } else { Task { await reminders.setOn(false) } }
                })) {
                    Text("Sync with Reminders on this Mac")
                    Text("Tasks you choose appear in a Reminders list called “\(RemindersSync.listTitle)”, and stay in step with it.")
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
                if reminders.status == .denied {
                    Button("Open System Settings", systemImage: "gear", action: openPrivacySettings)
                }
                if reminders.status == .on {
                    Button("Sync Now", systemImage: "arrow.triangle.2.circlepath") { reminders.scheduleSync() }
                }
            } header: {
                Text("Apple Reminders")
            } footer: {
                Text("To send a task, open it and turn on Send to Reminders. NorthTrace never reads or changes your other Reminders lists.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Sync with Reminders on this Mac?", isPresented: $confirmsOn, titleVisibility: .visible) {
            Button("Sync with Reminders") { Task { await reminders.setOn(true) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Helix reads every Reminders list, so while Helix's own Reminders sync is on it will copy these reminders into Helix. Turn it off in Helix first.")
        }
    }

    private var statusTitle: String {
        switch reminders.status {
        case .off: String(localized: "Off on this Mac")
        case .askingForAccess: String(localized: "Asking for access to Reminders…")
        case .denied: String(localized: "NorthTrace isn't allowed to use Reminders")
        case .unavailable: String(localized: "Reminders didn't answer")
        case .on: String(localized: "On")
        }
    }

    private var statusDetail: String? {
        switch reminders.status {
        case .denied:
            String(localized: "Allow NorthTrace under Privacy & Security ▸ Reminders in System Settings, then turn this on again.")
        case .unavailable:
            String(localized: "Try turning it off and on again. If it still doesn't answer, restart your Mac.")
        case .on:
            reminders.lastSynced.map { String(localized: "Last synced \($0.formatted(.relative(presentation: .named)))") }
        case .off, .askingForAccess:
            nil
        }
    }

    private var statusIcon: String {
        switch reminders.status {
        case .on: "checkmark.circle"
        case .off: "circle.slash"
        case .askingForAccess: "hourglass"
        case .denied, .unavailable: "exclamationmark.triangle"
        }
    }

    private func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
            NSWorkspace.shared.open(url)
        }
    }
}
