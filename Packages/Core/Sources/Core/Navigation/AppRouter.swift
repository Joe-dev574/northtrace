//
//  AppRouter.swift
//  Core
//
//  Ported from the navigation state in Helix 1's ContentView.swift (Phase 4, file 43). What a
//  window shows: the sidebar section and the item open in the detail column, with Back and
//  each section's last item. One per window; the Mac and the iPhone share it. Changes from
//  Helix:
//  - Section and item change together in one call. Helix reset the item on every section
//    change and then set it again with `DispatchQueue.main.async` "so the restored item wins",
//    which every jump had to remember.
//  - Items are `NavigationTarget`s, by their stable id. Helix held `PersistentIdentifier`s,
//    which are temporary until the first save, so its value factory saved the context as a
//    side effect (the Daily Log "randomly closes" bug). A stable id needs no early save.
//  - Opening a note by name is gone: Helix matched the title and, finding none, quietly made a
//    new note. Names are resolved by `SyncResolver.resolve(title:in:)` before anything opens.
//  - The state round-trips as `Saved`, so each window restores its own place at launch.
//

import Foundation
import Observation

@MainActor @Observable
public final class AppRouter {

    /// The sidebar section the window shows.
    public private(set) var section: SidebarSection
    /// The item open in the detail column, if any.
    public private(set) var detail: NavigationTarget?

    /// Where Back goes: the places left, newest last.
    public private(set) var history: [Place] = []
    /// The item last open in each section, so returning to a section shows it again
    /// (as Apple Notes and Mail do).
    private var lastDetail: [SidebarSection: NavigationTarget] = [:]

    /// How far Back can go.
    public static let historyLimit = 20

    public struct Place: Hashable, Codable, Sendable {
        public var section: SidebarSection
        public var detail: NavigationTarget?

        public init(section: SidebarSection, detail: NavigationTarget? = nil) {
            self.section = section
            self.detail = detail
        }
    }

    public init(section: SidebarSection = .start, detail: NavigationTarget? = nil) {
        self.section = section
        self.detail = detail
    }

    public var place: Place { Place(section: section, detail: detail) }
    public var canGoBack: Bool { !history.isEmpty }

    // MARK: - Moving

    /// Shows `newSection`, with the item last open there.
    public func select(_ newSection: SidebarSection) {
        guard newSection != section else { return }
        move(to: Place(section: newSection, detail: lastDetail[newSection]))
    }

    /// Opens `target` in `section`, or in its usual section when none is given.
    public func open(_ target: NavigationTarget, in section: SidebarSection? = nil) {
        move(to: Place(section: section ?? SidebarSection.home(of: target), detail: target))
    }

    /// Opens `target` in the current section (selecting a row in the list on screen).
    public func show(_ target: NavigationTarget?) {
        guard target != detail else { return }
        detail = target
        lastDetail[section] = target
    }

    public func goBack() {
        guard let previous = history.popLast() else { return }
        remember(section: section, detail: detail)
        section = previous.section
        detail = previous.detail
    }

    /// Forgets an item that no longer exists (purged, or merged away by duplicate repair),
    /// wherever the window remembers it.
    public func forget(_ target: NavigationTarget) {
        if detail == target { detail = nil }
        lastDetail = lastDetail.filter { $0.value != target }
        history = history.map { $0.detail == target ? Place(section: $0.section) : $0 }
    }

    private func move(to place: Place) {
        guard place != self.place else { return }
        history.append(self.place)
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        remember(section: section, detail: detail)
        section = place.section
        detail = place.detail
        remember(section: section, detail: detail)
    }

    private func remember(section: SidebarSection, detail: NavigationTarget?) {
        lastDetail[section] = detail
    }

    // MARK: - Restoring

    /// The window's place, for scene storage. Back history isn't kept across launches.
    public var saved: Data? { try? JSONEncoder().encode(place) }

    /// Restores a place saved by `saved`; unreadable data leaves the window where it is.
    public func restore(from data: Data?) {
        guard let data, let place = try? JSONDecoder().decode(Place.self, from: data) else { return }
        section = place.section
        detail = place.detail
        remember(section: section, detail: detail)
    }
}
