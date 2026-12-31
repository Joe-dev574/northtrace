//
//  DiagnosticsPane.swift
//  north_trace
//
//  Ported from Helix 1's Views/Settings/DiagnosticsPane.swift (Phase 10, file 108b):
//  Settings ▸ Diagnostics, the crash and performance reports MetricKit gave NorthTrace on this
//  Mac (`DiagnosticsLog`, Core), with Export… for a bug report and Clear. Changes from Helix:
//  - Its own Settings tab, reading the app's one log. Helix made a second service for the pane.
//  - Reports are worded here from Core's counts, with plurals ("1 crash"), and the kind's own
//    name; colours come from Design (`.danger`), not `.red`/`.blue`/`.green`.
//  - The file is read in the background when the tab opens, since reports carry MetricKit's
//    full JSON; Helix read it on the main thread.
//  - Export uses the system save panel through `fileExporter` and says when saving failed;
//    Clear asks first. Helix's export failed silently and Clear didn't ask.
//  Dropped: the unused `lastRefreshedAt`.
//

import Core
import Design
import SwiftUI
import UniformTypeIdentifiers

struct DiagnosticsPane: View {
    let log: DiagnosticsLog

    @State private var entries: [DiagnosticEntry] = []
    @State private var exportFile: DiagnosticsFile?
    @State private var confirmsClear = false
    @State private var exportError: String?

    var body: some View {
        Form {
            Section {
                ForEach(entries) { entry in
                    DiagnosticRow(entry: entry)
                }
                if entries.isEmpty {
                    Label {
                        VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                            Text("No reports yet")
                            Text("Reports appear here after NorthTrace crashes or stops responding, and once a day for performance.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } icon: {
                        Image(systemName: "checkmark.seal")
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Reports on This Mac")
            } footer: {
                Text("macOS gives these reports to NorthTrace about once a day, so a crash can take a day to appear. Up to \(DiagnosticsLog.capacity) are kept; the oldest go first.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Export Diagnostics…", systemImage: "square.and.arrow.up", action: export)
                    .disabled(entries.isEmpty)
                Button("Clear Diagnostics", systemImage: "trash", role: .destructive) { confirmsClear = true }
                    .disabled(entries.isEmpty)
                #if DEBUG
                Button("Add a Sample Report (Debug)", systemImage: "ladybug", action: addSample)
                #endif
            } header: {
                Text("Privacy")
            } footer: {
                Text("NorthTrace keeps these reports on this Mac and never sends them anywhere. An exported file holds technical details about NorthTrace and this Mac; share it only with people you trust.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task { await reload() }
        .fileExporter(isPresented: Binding(get: { exportFile != nil }, set: { if !$0 { exportFile = nil } }),
                      item: exportFile, contentTypes: [.json], defaultFilename: defaultFilename) { result in
            if case .failure(let error) = result { exportError = error.localizedDescription }
        }
        .confirmationDialog("Clear all diagnostics?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Clear Diagnostics", role: .destructive) {
                log.clear()
                entries = []
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The reports on this Mac are removed. This can't be undone.")
        }
        .alert("Couldn't export diagnostics", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK") {}
        } message: {
            Text(exportError ?? "")
        }
    }

    private var defaultFilename: String {
        String(localized: "NorthTrace Diagnostics \(Date.now.formatted(.iso8601.year().month().day()))")
    }

    /// Reads the file off the main actor: it can hold up to 100 reports of MetricKit's JSON.
    private func reload() async {
        let log = log
        entries = await Task.detached { log.entries() }.value
    }

    private func export() {
        guard let data = log.exportData() else { return }
        exportFile = DiagnosticsFile(data: data)
    }

    #if DEBUG
    /// Lets the pane be checked by hand: MetricKit only delivers in real use.
    private func addSample() {
        log.append(DiagnosticEntry(receivedAt: .now, kind: .problem, problems: .init(crashes: 1, hangs: 2),
                                   periodStart: .now.addingTimeInterval(-86_400), periodEnd: .now,
                                   json: "{\"sample\":true}"))
        Task { await reload() }
    }
    #endif
}

/// The log file's bytes, saved as JSON by Export.
private struct DiagnosticsFile: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
    }
}

/// One report: what it holds, when it came, and its kind.
private struct DiagnosticRow: View {
    let entry: DiagnosticEntry

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: entry.kind == .problem ? "exclamationmark.triangle" : "chart.bar")
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(title)
                    .lineLimit(2)
                Text("Received \(entry.receivedAt.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            StatusBadge(entry.kind.displayName, tint: tint)
        }
        .accessibilityElement(children: .combine)
    }

    private var tint: Color { entry.kind == .problem ? .danger : .secondary }

    private var title: String {
        switch entry.kind {
        case .daily:
            return String(localized: "Performance for the day")
        case .problem:
            let problems = entry.problems
            var parts: [String] = []
            if problems.crashes > 0 { parts.append(String(localized: "\(problems.crashes) crashes")) }
            if problems.hangs > 0 { parts.append(String(localized: "\(problems.hangs) hangs")) }
            if problems.cpuExceptions > 0 { parts.append(String(localized: "\(problems.cpuExceptions) times using too much processor")) }
            if problems.diskWriteExceptions > 0 { parts.append(String(localized: "\(problems.diskWriteExceptions) times writing too much to disk")) }
            return parts.isEmpty ? String(localized: "A problem report") : parts.formatted(.list(type: .and))
        }
    }
}
