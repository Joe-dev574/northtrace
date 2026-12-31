//
//  SyncDisplay.swift
//  Core
//
//  What Settings ▸ iCloud & Data says about sync (Phase 10, file 108), taken out of Helix 1's
//  SettingsSheet so it's tested. The switch is read at launch, so it and what this launch is
//  doing can differ until NorthTrace is opened again; this rule says which. A fact: the pane
//  words it.
//

import Foundation

public nonisolated enum SyncDisplay: Equatable, Sendable {
    /// The switch is on, but this launch isn't syncing: it starts when NorthTrace opens again.
    case startsNextLaunch
    /// The switch is off, but this launch is syncing: it stops when NorthTrace opens again.
    case stopsNextLaunch
    /// Syncing; `signedIn` is false while no iCloud account is signed in on this Mac.
    case syncing(signedIn: Bool)
    case off
    /// A test host: never synced.
    case testing
    /// iCloud couldn't start, so NorthTrace is using this Mac's copy; `reason` is the error.
    case unavailable(reason: String)

    /// - Parameters:
    ///   - status: what this launch is doing (`NorthTraceStore.SyncStatus`).
    ///   - switchOn: the stored switch (`NorthTraceStore.syncEnabledKey`).
    ///   - signedIn: whether an iCloud account is signed in (`ubiquityIdentityToken != nil`).
    public init(status: NorthTraceStore.SyncStatus, switchOn: Bool, signedIn: Bool) {
        switch status {
        case .runningTests:
            self = .testing
        case .syncing:
            self = switchOn ? .syncing(signedIn: signedIn) : .stopsNextLaunch
        case .turnedOff:
            self = switchOn ? .startsNextLaunch : .off
        case .unavailable(let reason):
            // Turning the switch off while iCloud couldn't start is what the person sees next.
            self = switchOn ? .unavailable(reason: reason) : .off
        }
    }
}
