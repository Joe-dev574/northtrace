//
//  SceneID.swift
//  north_trace
//
//  Ported from Helix 1's HelixSceneID.swift (Phase 4, file 41). The ids of the Mac app's
//  windows: `Window(id:)`, `openWindow(id:)` and `dismissWindow(id:)` use these, never a typed
//  string. Changes from Helix: the note window arrived with its feature (Phase 5, file 69);
//  the Welcome tour (file 109) and Help (file 110) with Phase 10; the main window's id with
//  File ▸ New Window in Phase 11 (journal #503).
//

enum SceneID {
    /// The main window (sidebar, list and detail). File ▸ New Window (⌥⌘N) opens another.
    static let main = "main"
    /// A note in its own window (`NoteWindow`), opened with the note's id.
    static let note = "note"
    /// The Welcome to NorthTrace tour (`OnboardingView`, file 109).
    static let welcome = "welcome"
    /// NorthTrace Help (`HelpWindow`, file 110).
    static let help = "help"
}
