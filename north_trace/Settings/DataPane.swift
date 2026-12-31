//
//  DataPane.swift
//  north_trace
//
//  Ported from the Data pane of Helix 1's Views/Settings/SettingsSheet.swift (Phase 10,
//  file 108): Settings ▸ iCloud & Data. The iCloud switch with what this launch is really
//  doing. Changes from Helix:
//  - The status is Core's `SyncDisplay` (tested), worded here; Helix worked it out in the view.
//  Dropped: every import and export (Helix's archive, legacy Markdown/JSON) and Trash All
//  Notes / Trash All Tasks. Joseph moved to NorthTrace with the debug importer in Phase 3 and
//  has used it daily since, so no Helix import ships (decision recorded in NorthTrace).
//

import Core
import Design
import SwiftData
import SwiftUI

struct DataPane: View {
    /// What this launch is doing, from when the store opened.
    let syncStatus: NorthTraceStore.SyncStatus

    @AppStorage(NorthTraceStore.syncEnabledKey) private var syncEnabled = true
    @AppStorage(SpotlightIndexer.includesNoteTextKey) private var spotlightNoteText = false

    var body: some View {
        let display = SyncDisplay(status: syncStatus, switchOn: syncEnabled,
                                  signedIn: FileManager.default.ubiquityIdentityToken != nil)
        Form {
            Section {
                Toggle("Sync with iCloud", isOn: $syncEnabled)
                Label {
                    VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                        Text(title(display))
                        Text(detail(display))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } icon: {
                    Image(systemName: icon(display))
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("iCloud")
            } footer: {
                Text("Keeps your notes, tasks, projects and Dev items the same on every device signed in to your iCloud account. Turning it on or off takes effect the next time you open NorthTrace.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Include note text in Spotlight", isOn: $spotlightNoteText)
            } header: {
                Text("Spotlight")
            } footer: {
                Text("Your notes, tasks and projects can be found from Spotlight (⌘Space) by their titles, projects and tags. Turn this on to find notes by their words too. Spotlight's index stays on this Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func title(_ display: SyncDisplay) -> String {
        switch display {
        case .startsNextLaunch: String(localized: "Starts the next time you open NorthTrace")
        case .stopsNextLaunch: String(localized: "Stops the next time you open NorthTrace")
        case .syncing(true): String(localized: "Syncing with iCloud")
        case .syncing(false): String(localized: "Waiting for iCloud")
        case .off: String(localized: "Sync is off")
        case .testing: String(localized: "Sync is off while NorthTrace is being tested")
        case .unavailable: String(localized: "iCloud sync couldn't start")
        }
    }

    private func detail(_ display: SyncDisplay) -> String {
        switch display {
        case .startsNextLaunch, .stopsNextLaunch:
            String(localized: "Quit and reopen NorthTrace to finish the change.")
        case .syncing(true):
            String(localized: "Changes you make here appear on your other devices, and theirs appear here.")
        case .syncing(false):
            String(localized: "Sign in to iCloud in System Settings to sync.")
        case .off, .testing:
            String(localized: "Your notes and tasks are kept on this Mac only.")
        case .unavailable(let reason):
            String(localized: "NorthTrace is using this Mac's copy of your data. Reason: \(reason)")
        }
    }

    private func icon(_ display: SyncDisplay) -> String {
        switch display {
        case .syncing: "icloud"
        case .startsNextLaunch, .stopsNextLaunch: "arrow.clockwise.icloud"
        case .off, .testing: "icloud.slash"
        case .unavailable: "exclamationmark.icloud"
        }
    }
}
