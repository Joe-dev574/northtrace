//
//  SettingsView.swift
//  north_trace
//
//  NorthTrace ▸ Settings… (⌘,), new in Phase 9 (file 104) for the Grok pane. Helix's settings
//  were one sheet (Views/Settings/SettingsSheet.swift) ported in Phase 10; the Mac's own
//  Settings window with a tab per area is the system's way, so the other areas join this
//  TabView as their files arrive: Appearance (file 106), Constitutions (file 107), Reminders and
//  iCloud & Data (file 108, Helix's Integrations and Data panes; the rest of Helix's sheet is
//  after the first release or isn't needed, see the plan note), and Diagnostics (file 108b).
//

import Connector
import Core
import SwiftUI

struct SettingsView: View {
    let connector: ConnectorServer
    let reminders: RemindersSync
    let calendar: CalendarSync
    let diagnostics: DiagnosticsLog
    /// What this launch is doing with iCloud; `nil` when the store didn't open, which hides the
    /// tabs that need it.
    let syncStatus: NorthTraceStore.SyncStatus?

    var body: some View {
        TabView {
            Tab("Appearance", systemImage: "paintpalette") {
                AppearancePane()
            }
            Tab("Reminders", systemImage: "checklist") {
                RemindersPane(reminders: reminders)
            }
            Tab("Calendar", systemImage: "calendar") {
                CalendarPane(calendar: calendar)
            }
            if let syncStatus {
                Tab("iCloud & Data", systemImage: "icloud") {
                    DataPane(syncStatus: syncStatus)
                }
                Tab("Constitutions", systemImage: "scroll") {
                    ConstitutionsPane()
                }
            }
            Tab("Grok", systemImage: "sparkles") {
                GrokConnectorPane(connector: connector)
            }
            Tab("Diagnostics", systemImage: "stethoscope") {
                DiagnosticsPane(log: diagnostics)
            }
        }
        .frame(minWidth: 520, idealWidth: 600, minHeight: 460, idealHeight: 620)
    }
}
