//
//  CalendarSync.swift
//  north_trace
//
//  Ported from Helix 1's Services/CalendarService.swift (Phase 10d; split): the Mac app's link
//  to Apple Calendar. This file turns it on and off, finds NorthTrace's calendar, decides when
//  to sync and reads events for the screens; CalendarSync+Pass.swift carries out what
//  `CalendarPlan` (Core, tested) decides for tasks. Changes from Helix:
//  - Off until it's turned on, on each Mac (Settings ▸ Calendar), like Reminders.
//  - Tasks added to Calendar go into a calendar of NorthTrace's own, "NorthTrace", the only
//    one it writes; Helix wrote them into the default calendar among the person's own events.
//    Every calendar is read for the screens (Calendar, Today), never changed by the sync.
//  - One EventKit store, Reminders' (`RemindersSync.store`), handed in rather than reached
//    through a singleton.
//  - Every task change reaches Calendar through one place, a pass after each save, as with
//    Reminders; Helix pushed from the task screen's switch.
//  - Access refused and "Calendar didn't answer" are told apart; saves that fail are logged
//    (Helix's `try?` dropped them).
//  Dropped: the access path before macOS 14.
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
final class CalendarSync {

    enum Status: Equatable {
        /// Turned off on this Mac (the default).
        case off
        case askingForAccess
        /// Calendar access was refused: it's given in System Settings.
        case denied
        /// macOS's Calendar service didn't answer, or NorthTrace's calendar couldn't be made.
        case unavailable
        case on
    }

    /// The person's choice on this Mac.
    static let isOnKey = "calendar.isOn"
    /// The name NorthTrace gives its calendar.
    static let calendarTitle = "NorthTrace"
    private static let calendarIDKey = "calendar.calendarID"
    /// The events this Mac read on its last pass (`CalendarPlan`'s `seen`).
    static let seenKey = "calendar.seenIDs"

    private(set) var status = Status.off
    private(set) var lastSynced: Date?
    /// Goes up whenever Calendar changes, so screens showing events read them again.
    private(set) var changeCount = 0

    @ObservationIgnored let store: EKEventStore
    @ObservationIgnored private(set) var context: ModelContext?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var syncRequested = false

    init(store: EKEventStore) {
        self.store = store
    }

    var isOn: Bool { UserDefaults.standard.bool(forKey: Self.isOnKey) }

    /// Starts syncing if it's on. Once per launch; never in tests or an in-memory store.
    func start(in context: ModelContext) {
        guard self.context == nil else { return }
        let launch = NorthTraceStore.LaunchContext.current()
        guard !launch.isUnitTestHost, !launch.inMemoryRequested else { return }
        self.context = context
        if isOn { Task { await turnOn() } }
    }

    /// Turns Calendar on or off on this Mac.
    func setOn(_ on: Bool) async {
        UserDefaults.standard.set(on, forKey: Self.isOnKey)
        if on { await turnOn() } else { turnOff() }
    }

    private func turnOn() async {
        guard context != nil, status != .on else { return }
        status = .askingForAccess
        do {
            guard try await store.requestFullAccessToEvents() else {
                status = .denied
                return
            }
        } catch {
            AppLog.calendar.error("Asking for Calendar access failed: \(error.localizedDescription)")
            status = .unavailable
            return
        }
        guard northTraceCalendar() != nil else {
            status = .unavailable
            return
        }
        status = .on
        observe()
        scheduleSync()
        AppLog.calendar.info("Calendar sync is on")
    }

    private func turnOff() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        scheduled?.cancel()
        status = .off
        changeCount += 1
        AppLog.calendar.info("Calendar sync is off")
    }

    // MARK: - When to sync

    private func observe() {
        let watched: [(Notification.Name, AnyObject?)] = [
            (.EKEventStoreChanged, store),
            (ModelContext.didSave, context),
            (NSApplication.didBecomeActiveNotification, nil),
        ]
        observers = watched.map { name, object in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] note in
                let calendarChanged = note.name == .EKEventStoreChanged
                MainActor.assumeIsolated {
                    if calendarChanged { self?.changeCount += 1 }
                    self?.scheduleSync()
                }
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
            self.syncNow()
            self.lastSynced = .now
            self.isSyncing = false
            if self.syncRequested {
                self.syncRequested = false
                self.scheduleSync()
            }
        }
    }

    // MARK: - NorthTrace's calendar

    /// NorthTrace's own calendar, made on first use. Found by its identifier on this Mac, so
    /// renaming or recolouring it in Calendar is fine. Only the first time on a Mac is it looked
    /// for by its name: another Mac may already have made it, and it arrives through iCloud.
    func northTraceCalendar() -> EKCalendar? {
        let calendars = store.calendars(for: .event)
        if let id = UserDefaults.standard.string(forKey: Self.calendarIDKey),
           let calendar = calendars.first(where: { $0.calendarIdentifier == id }) {
            return calendar
        }
        if let calendar = calendars.first(where: { $0.title == Self.calendarTitle && $0.allowsContentModifications }) {
            UserDefaults.standard.set(calendar.calendarIdentifier, forKey: Self.calendarIDKey)
            return calendar
        }
        guard let source = store.defaultCalendarForNewEvents?.source else {
            AppLog.calendar.error("No Calendar account to make NorthTrace's calendar in")
            return nil
        }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = Self.calendarTitle
        calendar.source = source
        do {
            try store.saveCalendar(calendar, commit: true)
        } catch {
            AppLog.calendar.error("Making NorthTrace's calendar failed: \(error.localizedDescription)")
            return nil
        }
        UserDefaults.standard.set(calendar.calendarIdentifier, forKey: Self.calendarIDKey)
        AppLog.calendar.info("Made the NorthTrace calendar")
        return calendar
    }

    // MARK: - Reading events for the screens

    /// Every event from every calendar that starts in `range`, by start time. Empty when
    /// Calendar is off on this Mac.
    func events(in range: Range<Date>) -> [EKEvent] {
        guard status == .on else { return [] }
        let predicate = store.predicateForEvents(withStart: range.lowerBound, end: range.upperBound, calendars: nil)
        return store.events(matching: predicate).sorted { $0.startDate < $1.startDate }
    }

    /// The events of the day containing `date`.
    func events(onDayOf date: Date, calendar: Calendar = .current) -> [EKEvent] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return events(in: start..<end)
    }
}
