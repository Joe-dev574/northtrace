//
//  NorthTraceApp.swift
//  north_trace
//
//  Ported from Helix 1's HelixApp.swift (Phase 4, file 45). Puts the Mac app together: the one
//  store, the one undo history, the theme, the windows and the menu commands. Launch work runs
//  once, from `LaunchWork` (Core). Changes from Helix:
//  - A store that won't open shows `StoreUnavailableView` instead of an alert offering a
//    temporary store (decision FF543A9D).
//  - Dropped: the old theme-name rewrite (no legacy names in NorthTrace) and the menu-bar
//    extra (after the first release). The note window, Settings and Help arrive with their
//    features (Phase 5; Phase 9 file 104 with the Claude tab; Phase 10: Settings, the Welcome
//    tour and Help).
//

import Connector
import Core
import Design
import OSLog
import SwiftData
import SwiftUI

@main
struct NorthTraceApp: App {
    /// Receives clicked Spotlight results, which reach the app rather than a window (Phase 10d).
    @NSApplicationDelegateAdaptor(NorthTraceAppDelegate.self) private var appDelegate

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    /// The app's only store, opened once per process on first use (after the single-instance
    /// check in `init`). Every scene gets this container; nothing else creates one.
    private static let store = NorthTraceStore.open()

    /// The store's main context, for work that starts outside a view and can't carry a model:
    /// a shared note's file is made after the menu that offered it has gone
    /// (`NoteExportFile`), and only its id travels.
    static var mainContext: ModelContext? { store.container?.mainContext }

    /// The one app-wide undo history (Edit ▸ Undo, ⌘Z, the toolbar button), installed on the
    /// store's main context so every change made through Core lands in it.
    private static let undo = AppUndo()

    /// The link to Apple Reminders (Mac only; off until it's turned on on this Mac).
    fileprivate static let reminders = RemindersSync()
    /// The link to Apple Calendar (Mac only; off until it's turned on on this Mac). It shares
    /// Reminders' EventKit store, so the app opens one connection.
    fileprivate static let calendar = CalendarSync(store: reminders.store)
    /// Keeps the system's Spotlight search in step with the library (Phase 10d).
    private static let spotlight = SpotlightIndexer()

    /// The Claude connector (Mac only; off until it's turned on on this Mac, never in tests).
    fileprivate static let connector = ConnectorServer(
        version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")

    /// Crash and performance reports from MetricKit, kept on this Mac for Settings ▸ Diagnostics
    /// (file 108b). Never started in a test host.
    fileprivate static let diagnostics = DiagnosticsRecorder(log: .standard())

    init() {
        SingleInstanceGuard.handOffIfAlreadyRunning()
        AppLog.app.info("NorthTrace launched")
        // Even when the store won't open: a crash there is worth a report.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            Self.diagnostics.start()
        }
        // Before the first window, so the first change is already on the undo history.
        Self.store.container?.mainContext.undoManager = Self.undo.manager
    }

    private var theme: WorkspaceTheme { WorkspaceTheme(storedValue: storedTheme) }

    var body: some Scene {
        WindowGroup(id: SceneID.main) {
            Group {
                switch Self.store {
                case .ready(let container, _):
                    RootView()
                        // The Welcome tour, the first time a main window appears (file 109).
                        .modifier(OnboardingPresenter())
                        .northTraceScene(container: container, undo: Self.undo, theme: theme)
                        // Once per launch, whichever window comes first.
                        .task {
                            // A new library on a Mac also gets the Welcome note (file 111).
                            LaunchWork.start(in: container.mainContext, welcomeNoteBy: .thisMac)
                            Self.reminders.start(in: container.mainContext)
                            Self.calendar.start(in: container.mainContext)
                            Self.spotlight.start(in: container.mainContext)
                            // Claude's tools read and change the app's one main context (file 102).
                            Self.connector.startIfEnabled(toolbox: NorthTraceToolbox(context: container.mainContext, device: .thisMac))
                        }
                case .failed(let failure):
                    StoreUnavailableView(failure: failure)
                        .workspaceThemed(theme)
                }
            }
            .background { MainWindowRegistration() }
        }
        .defaultSize(width: 1100, height: 700)
        .commands {
            UndoCommands(undo: Self.undo)
            NavigationCommands()
            CommandPaletteCommands()
            NewItemCommands()
            NoteCommands()
            // Format ▸ Font (Bold, Italic, Underline…), which the note editor reads back as
            // meaning. It rode on the debug-only Editor Spike window until Phase 5's wrap-up.
            TextFormattingCommands()
            HelpCommands()
        }

        // The Welcome to NorthTrace tour (file 109): once on a Mac's first launch, and from Help.
        Window("Welcome to NorthTrace", id: SceneID.welcome) {
            OnboardingView()
                .workspaceThemed(theme)
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(.suppressed)

        // NorthTrace Help (file 110): Help ▸ NorthTrace Help (⌘?).
        Window("NorthTrace Help", id: SceneID.help) {
            HelpWindow()
                .workspaceThemed(theme)
        }
        .defaultSize(width: 820, height: 640)

        // A note in its own window: Open in New Window on a note's menu (file 69).
        WindowGroup(id: SceneID.note, for: UUID.self) { $noteID in
            if let container = Self.store.container, let noteID {
                NoteWindow(noteID: noteID).northTraceScene(container: container, undo: Self.undo, theme: theme)
            }
        }
        .defaultSize(width: 760, height: 640)

        // NorthTrace ▸ Settings… (⌘,): a tab per area (files 104–108b).
        Settings {
            // The store, for the iCloud & Data and Constitutions tabs; without it the others work.
            switch Self.store {
            case .ready(let container, let syncStatus):
                SettingsView(connector: Self.connector, reminders: Self.reminders, calendar: Self.calendar,
                             diagnostics: Self.diagnostics.log, syncStatus: syncStatus)
                    .northTraceScene(container: container, undo: Self.undo, theme: theme)
            case .failed:
                SettingsView(connector: Self.connector, reminders: Self.reminders, calendar: Self.calendar,
                             diagnostics: Self.diagnostics.log, syncStatus: nil)
                    .workspaceThemed(theme)
            }
        }
    }
}

/// Remembers how to open the main window, including after it has been closed, so a hand-off
/// from a second launch can show one.
private struct MainWindowRegistration: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onAppear { MainWindowOpener.register { openWindow(id: SceneID.main) } }
    }
}

private extension View {
    /// What every window's content needs: the store, the undo history, Reminders, Calendar and the theme.
    func northTraceScene(container: ModelContainer, undo: AppUndo, theme: WorkspaceTheme) -> some View {
        modelContainer(container)
            .environment(undo)
            .environment(NorthTraceApp.reminders)
            .environment(NorthTraceApp.calendar)
            .workspaceThemed(theme)
    }
}
