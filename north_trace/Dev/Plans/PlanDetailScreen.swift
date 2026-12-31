//
//  PlanDetailScreen.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/BuildPlanDetailView.swift (Phase 8, file 91; 1,540 lines),
//  split into this screen and PlanWording, PlanHeader (with the references section),
//  PlanDocumentSections, PlanPhasesSection, PlanTasksSection and PlanLinksSection, with the
//  edits and the export in Core (BuildPlan+Editing, PlanExport, both tested). Changes from Helix:
//  - A grouped form like the other Dev screens. The Next button and the Missing links scroll
//    to the place they name, and open a phase they go to.
//  - The toolbar is fixed: Export (Copy as Markdown, Save as Spec-Kit Package…) and the Plan
//    menu (stage changes, Move to Trash). Its items never change with the plan's stage.
//  - Move to Trash takes the plan's tasks with it (decision 9CE7EC8C) and is undoable;
//    Helix deleted for good after a confirmation (file 96 reworks Dev deletion).
//  - The Spec-Kit package is chosen with the folder panel's sheet, not a modal run loop, and
//    a failure is shown, not only logged.
//  Dropped: the orphan sweep of promoted tasks at every visit (the link is a relationship now)
//  and twelve `onChange` handlers that stamped the plan (each edit stamps itself).
//

import AppKit
import Core
import Design
import OSLog
import SwiftData
import SwiftUI

struct PlanDetailScreen: View {
    let plan: BuildPlan

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var showsShipReadiness = false
    @State private var scrollTarget: PlanNextAction.Place?
    @State private var expandedPhases: Set<UUID> = []
    @State private var copied = false
    @State private var exportError: String?
    @State private var trashing: DevTrashRequest?

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        ScrollViewReader { proxy in
            Form {
                PlanHeader(plan: plan, theme: theme, go: { scrollTarget = $0 }, shipIt: { showsShipReadiness = true })
                PlanDocumentSections(plan: plan, theme: theme)
                PlanPhasesSection(plan: plan, theme: theme, expanded: $expandedPhases)
                PlanTasksSection(plan: plan, theme: theme)
                PlanLinksSection(plan: plan, theme: theme)
                PlanReferencesSection(plan: plan, theme: theme)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .onChange(of: scrollTarget) { _, target in
                guard let target else { return }
                if case .phase(let id) = target { expandedPhases.insert(id) }
                withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(target, anchor: .top) }
                scrollTarget = nil
            }
        }
        .navigationTitle(plan.title.isEmpty ? String(localized: "Untitled Plan") : plan.title)
        .toolbar { toolbar }
        .devTrashConfirmation($trashing)
        .onAppear {
            // The phase being built (or the next one) starts open.
            if let phase = plan.currentPhase ?? plan.nextUpcomingPhase { expandedPhases.insert(phase.id) }
        }
        .sheet(isPresented: $showsShipReadiness) {
            ShipReadinessSheet(readiness: ShipReadiness(plan: plan)) {
                UndoStep.perform(String(localized: "Ship Plan"), undoManager: context.undoManager) { plan.ship() }
            }
        }
        .alert("Couldn't Save the Package", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK") { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    // MARK: - Toolbar (fixed)

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Copy as Markdown", systemImage: "doc.on.doc", action: copyMarkdown)
                Button("Save as Spec-Kit Package…", systemImage: "folder.badge.plus", action: savePackage)
            } label: {
                Label(copied ? "Copied" : "Export", systemImage: copied ? "checkmark" : "square.and.arrow.up")
                    .contentTransition(.symbolEffect(.replace))
            }
            .help("Copy the plan as Markdown, or save it as files for a coding agent")
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                PlanStageActions(plan: plan) { showsShipReadiness = true }
                Divider()
                Button("Move to Trash…", systemImage: "trash", role: .destructive) {
                    trashing = DevTrashRequest(plan)
                }
            } label: {
                Label("Plan", systemImage: "ellipsis.circle")
            }
            .help("Change the plan's stage, or move it to the Trash")
        }
    }

    // MARK: - Export

    private func copyMarkdown() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(PlanExport.markdown(of: plan), forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    /// Writes the package's files into a new folder named after the plan, inside the folder
    /// the person picks, then shows it in the Finder.
    private func savePackage() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Save Here")
        panel.message = String(localized: "Choose where to put the plan's folder of Markdown files.")
        let files = PlanExport.files(of: plan)
        let folderName = PlanExport.folderName(for: plan)
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let base = panel.url else { return }
            let folder = base.appending(path: folderName, directoryHint: .isDirectory)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for file in files {
                    try file.text.write(to: folder.appending(path: file.name), atomically: true, encoding: .utf8)
                }
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            } catch {
                AppLog.dev.error("Spec-Kit package not saved: \(error.localizedDescription, privacy: .public)")
                exportError = error.localizedDescription
            }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            panel.begin(completionHandler: finish)
        }
    }
}
