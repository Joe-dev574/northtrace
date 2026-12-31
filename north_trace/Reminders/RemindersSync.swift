//
//  RemindersSync.swift
//  north_trace
//
//  Ported from Helix 1's Services/RemindersSync.swift (Phase 6, file 77; split): the Mac app's
//  link to Apple Reminders. This file turns the sync on and off, finds NorthTrace's list and
//  decides when to sync; RemindersSync+Pass.swift reads the list and carries out what
//  `ReminderPlan` (Core, tested) decides. Changes from Helix:
//  - Off until it's turned on, on each Mac (Settings, Phase 10; until then the debug-only
//    File ▸ Sync with Reminders). Helix 1 stays the daily app until the switch, and it reads
//    every Reminders list.
//  - One list of NorthTrace's own, "NorthTrace", is the only list it reads or writes. Helix
//    read every list and imported every open reminder; it never touches Helix's lists.
//  - Only tasks the person sends (the task's "Send to Reminders") get reminders; a reminder
//    deleted in Reminders unlinks its task, which stays (decision 9B6D0BA6).
//  - Every task change reaches Reminders through one place: after each save of the store,
//    a sync pass. Helix pushed from each screen (and from seven `.onChange` handlers on the task
//    screen), so a new screen that forgot to push left Reminders behind.
//  - A sync isn't an edit: its changes are kept off the undo history.
//  - "Reminders didn't respond" is told apart from a refusal (Helix's plan for its own app).
//  Dropped: the Helix Capture list, its rename and its photos (Capture is its own model,
//  Phase 10b), expanding X's short links (only Capture needed it), access before macOS 14, and
//  the `remindersDidSync` notification nobody needed.
//

import AppKit
import Core
import Design
import EventKit
import Foundation
import Observation
import OSLog
import SwiftData

@MainActor
@Observable
final class RemindersSync {

    enum Status: Equatable {
        /// Turned off on this Mac (the first-release default until the switch from Helix).
        case off
        case askingForAccess
        /// Reminders access was refused: it's given in System Settings.
        case denied
        /// macOS's Reminders service didn't answer, or NorthTrace's list couldn't be made.
        case unavailable
        case on
    }

    /// The person's choice on this Mac. Per Mac, as it's about this Mac talking to Reminders.
    static let isOnKey = "reminders.isOn"
    /// The name NorthTrace gives its list.
    static let listTitle = "NorthTrace"
    private static let listIDKey = "reminders.listID"
    /// The reminders this Mac read on its last pass (`ReminderPlan`'s `seen`).
    static let seenKey = "reminders.seenIDs"

    private(set) var status = Status.off
    private(set) var lastSynced: Date?

    @ObservationIgnored let store = EKEventStore()
    @ObservationIgnored private(set) var context: ModelContext?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var periodic: Task<Void, Never>?
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var syncRequested = false

    /// How often to sync while the app is open: reminders added on the phone arrive through
    /// iCloud, and Reminders' change notice doesn't always fire for them.
    private static let interval: Duration = .seconds(5 * 60)

    var isOn: Bool { UserDefaults.standard.bool(forKey: Self.isOnKey) }

    /// Starts syncing if it's on. Once per launch; never in tests or an in-memory store.
    func start(in context: ModelContext) {
        guard self.context == nil else { return }
        let launch = NorthTraceStore.LaunchContext.current()
        guard !launch.isUnitTestHost, !launch.inMemoryRequested else { return }
        self.context = context
        if isOn { Task { await turnOn() } }
    }

    /// Turns the sync on or off on this Mac.
    func setOn(_ on: Bool) async {
        UserDefaults.standard.set(on, forKey: Self.isOnKey)
        if on { await turnOn() } else { turnOff() }
    }

    private func turnOn() async {
        guard context != nil, status != .on else { return }
        status = .askingForAccess
        do {
            guard try await store.requestFullAccessToReminders() else {
                status = .denied
                return
            }
        } catch {
            // Not a refusal: macOS's Reminders service didn't answer (seen after Xcode quit).
            AppLog.reminders.error("Asking for Reminders access failed: \(error.localizedDescription)")
            status = .unavailable
            return
        }
        guard list() != nil else {
            status = .unavailable
            return
        }
        status = .on
        observe()
        scheduleSync()
        AppLog.reminders.info("Reminders sync is on")
    }

    private func turnOff() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        periodic?.cancel()
        scheduled?.cancel()
        status = .off
        AppLog.reminders.info("Reminders sync is off")
    }

    // MARK: - When to sync

    private func observe() {
        let watched: [(Notification.Name, AnyObject?)] = [
            (.EKEventStoreChanged, store),
            (ModelContext.didSave, context),
            (NSApplication.didBecomeActiveNotification, nil),
        ]
        observers = watched.map { name, object in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleSync() }
            }
        }
        periodic = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.interval)
                self?.scheduleSync()
            }
        }
    }

    /// Gathers a burst of changes (a sync's own saves send them too) into one pass, shortly
    /// after the last. A change during a pass gets one more pass afterwards.
    func scheduleSync() {
        guard status == .on else { return }
        if isSyncing {
            syncRequested = true
            return
        }
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled, let self else { return }
            self.isSyncing = true
            await self.syncNow()
            self.lastSynced = .now
            self.isSyncing = false
            if self.syncRequested {
                self.syncRequested = false
                self.scheduleSync()
            }
        }
    }

    // MARK: - NorthTrace's list

    /// NorthTrace's own list, made on first use. Found by its identifier on this Mac, so
    /// renaming it in Reminders is fine. Only the first time on a Mac is it looked for by its
    /// name: another Mac may already have made it, and it arrives through iCloud.
    func list() -> EKCalendar? {
        let lists = store.calendars(for: .reminder)
        if let id = UserDefaults.standard.string(forKey: Self.listIDKey),
           let list = lists.first(where: { $0.calendarIdentifier == id }) {
            return list
        }
        if let list = lists.first(where: { $0.title == Self.listTitle && $0.allowsContentModifications }) {
            UserDefaults.standard.set(list.calendarIdentifier, forKey: Self.listIDKey)
            return list
        }
        guard let source = store.defaultCalendarForNewReminders()?.source else {
            AppLog.reminders.error("No Reminders account to make NorthTrace's list in")
            return nil
        }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = Self.listTitle
        list.source = source
        do {
            try store.saveCalendar(list, commit: true)
        } catch {
            AppLog.reminders.error("Making NorthTrace's Reminders list failed: \(error.localizedDescription)")
            return nil
        }
        UserDefaults.standard.set(list.calendarIdentifier, forKey: Self.listIDKey)
        AppLog.reminders.info("Made the NorthTrace Reminders list")
        return list
    }
}
