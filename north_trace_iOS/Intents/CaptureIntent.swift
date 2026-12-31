//
//  CaptureIntent.swift
//  north_trace_iOS
//
//  Capture with Siri, Shortcuts or the Action button on iPhone and iPad (Phase 10b, file 114,
//  from Helix Capture's CaptureIntent and Helix 1's HelixIntents): say or type something and
//  what kind it is, and it waits in Capture on the Mac. It runs in the background without
//  opening the app. Changes from Helix:
//  - It makes a `Capture` through Core's `Capture.make`, which syncs as it is. Helix Capture
//    wrote a reminder, with the kind as a marker line in its notes.
//  - It checks Premium first, as the app does: without it, the action explains what Premium
//    is and opens nothing, so Siri can't get round the lock (decision B1FF71CD).
//  - `supportedModes` (background), not the deprecated `openAppWhenRun`.
//  Show Today and reading on the phone come with Phase 10c.
//

import AppIntents
import Core
import Foundation
import SwiftData
import UIKit

/// A capture's kind, for Siri and Shortcuts. The raw values are Core's `CaptureKind` raw
/// values, which saved shortcuts keep: never rename them.
enum CaptureKindAppEnum: String, AppEnum {
    case idea, issue, inspiration, note

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Kind"
    static let caseDisplayRepresentations: [CaptureKindAppEnum: DisplayRepresentation] = [
        .idea: DisplayRepresentation(title: "Idea", image: .init(systemName: "lightbulb")),
        .issue: DisplayRepresentation(title: "Issue", image: .init(systemName: "ladybug")),
        .inspiration: DisplayRepresentation(title: "Inspiration", image: .init(systemName: "sparkles")),
        .note: DisplayRepresentation(title: "Note", image: .init(systemName: "note.text")),
    ]

    var kind: CaptureKind { CaptureKind(rawValue: rawValue) ?? .defaultKind }
}

struct CaptureIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture"
    static let description = IntentDescription(
        "Saves an idea, issue, inspiration or note to NorthTrace. It waits in Capture on your Mac until you sort it.",
        categoryName: "Capture")
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Text", requestValueDialog: "What's on your mind?")
    var text: String

    @Parameter(title: "Kind", default: .note)
    var kind: CaptureKindAppEnum

    static var parameterSummary: some ParameterSummary {
        Summary("Capture \(\.$text) as \(\.$kind)")
    }

    @MainActor
    func perform() async throws -> some ProvidesDialog {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { throw $text.needsValueError("What's on your mind?") }
        // Everything that can stop or restart the action comes before the capture is made.
        guard await Self.hasPremium() else { throw CaptureIntentError.needsPremium }
        guard let context = NorthTraceIOSApp.mainContext else { throw CaptureIntentError.libraryUnavailable }
        Capture.make(text: words, kind: kind.kind, deviceName: UIDevice.current.name, in: context)
        try context.save()
        return .result(dialog: "Saved to Capture. It's waiting on your Mac.")
    }

    /// The same answer as `PremiumGate`: a debug build counts as Premium unless launched with
    /// `-NorthTracePremium NO`; every other build asks StoreKit.
    private static func hasPremium() async -> Bool {
        #if DEBUG
        let override = UserDefaults.standard.object(forKey: PremiumAccess.debugOverrideKey) as? Bool ?? true
        #else
        let override: Bool? = nil
        #endif
        return PremiumAccess.isPremium(await PremiumTransactions.currentEntitlements(), override: override)
    }
}

enum CaptureIntentError: Error, CustomLocalizedStringResourceConvertible {
    case needsPremium
    case libraryUnavailable

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .needsPremium:
            "Capturing on iPhone and iPad comes with NorthTrace Premium. Open NorthTrace to get it, or to restore a purchase."
        case .libraryUnavailable:
            "NorthTrace couldn't open your library. Open NorthTrace to see why."
        }
    }
}

struct NorthTracePhoneShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureIntent(),
            phrases: [
                "Capture in \(.applicationName)",
                "New \(\.$kind) in \(.applicationName)",
                "Add to \(.applicationName)",
            ],
            shortTitle: "Capture",
            systemImageName: "tray.and.arrow.down"
        )
    }
}
