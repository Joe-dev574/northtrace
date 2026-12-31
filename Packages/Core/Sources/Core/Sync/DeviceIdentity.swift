//
//  DeviceIdentity.swift
//  Core
//
//  Phase 2 (SyncResolver), new in NorthTrace. Which device made the last edit to a note's text,
//  so an open editor can tell its own saves (echoed back by sync) from another device's edit,
//  and the banner can say where the change came from.
//

import Foundation

/// This install of NorthTrace: a stable id and a name people recognise ("Joseph's MacBook Pro").
public nonisolated struct DeviceIdentity: Equatable, Sendable {
    /// `UserDefaults` key for the generated id. Never synced: each install has its own.
    public static let idKey = "sync.deviceID"

    /// Random per install, kept for the life of the install.
    public let id: String
    /// The device's name, as the system reports it. Shown in the conflict banner only.
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    /// This install's identity: the stored id (created the first time) with `name`. The apps
    /// pass the system's device name (`Host.current().localizedName` on the Mac).
    public static func load(defaults: UserDefaults = .standard, name: String) -> DeviceIdentity {
        if let stored = defaults.string(forKey: idKey), !stored.isEmpty {
            return DeviceIdentity(id: stored, name: name)
        }
        let id = UUID().uuidString
        defaults.set(id, forKey: idKey)
        return DeviceIdentity(id: id, name: name)
    }
}
