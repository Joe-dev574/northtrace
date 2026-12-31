//
//  NorthTraceStore.swift
//  Core
//
//  Phase 2, file 30, reworked from Helix 1's HelixPersistence (HelixSchema.swift). Changes:
//  - The store's location is chosen here (decision FF543A9D): the App Group container, in
//    Library/Application Support/NorthTrace/NorthTrace.store. Helix's store ended up in its App
//    Group only because `ModelConfiguration` defaults to `groupContainer: .automatic`.
//  - Tests never open the real store. Helix's unit-test host turned sync off but still opened
//    the person's own data file; UI tests opened it too. Here the unit-test host and UI tests
//    (launch argument `-NorthTraceInMemoryStore`, debug builds) get an in-memory store.
//  - No silent in-memory fallback. When Helix's file couldn't open, it ran on an empty
//    in-memory store, and anything typed was lost on quit. Here the open fails visibly
//    (`OpenResult.failed`) and the app shows why, without touching the file.
//  - Which store to open is a pure, tested rule (`plan(for:)`); logging uses AppLog.
//

import Design
import Foundation
import OSLog
import SwiftData

/// The one owner of NorthTrace's `ModelContainer`. Each app opens it once at launch and hands
/// the container to every scene; nothing else creates a container or context.
public nonisolated enum NorthTraceStore {

    /// The iCloud container every NorthTrace device syncs through.
    public static let cloudKitContainerID = "iCloud.com.tnt.NorthTrace"
    /// The App Group whose container holds the store.
    public static let appGroupID = "group.com.tnt.NorthTrace"
    /// `UserDefaults` key for "Sync with iCloud" (Settings, Phase 10). On unless turned off;
    /// read once at launch, so a change applies next launch.
    public static let syncEnabledKey = "sync.iCloudEnabled"
    /// Launch argument UI tests pass so the app runs on an in-memory store (debug builds only).
    public static let inMemoryLaunchArgument = "-NorthTraceInMemoryStore"

    // MARK: - The launch rule

    /// What the launching process knows about itself.
    public struct LaunchContext: Equatable, Sendable {
        public var isUnitTestHost: Bool
        public var inMemoryRequested: Bool
        public var wantsSync: Bool

        public init(isUnitTestHost: Bool, inMemoryRequested: Bool, wantsSync: Bool) {
            self.isUnitTestHost = isUnitTestHost
            self.inMemoryRequested = inMemoryRequested
            self.wantsSync = wantsSync
        }

        /// The context of this process.
        public static func current(
            environment: [String: String] = ProcessInfo.processInfo.environment,
            arguments: [String] = ProcessInfo.processInfo.arguments,
            defaults: UserDefaults = .standard
        ) -> LaunchContext {
            #if DEBUG
            let inMemoryRequested = arguments.contains(inMemoryLaunchArgument)
            #else
            let inMemoryRequested = false
            #endif
            return LaunchContext(
                isUnitTestHost: environment["XCTestConfigurationFilePath"] != nil
                    || environment["XCTestBundlePath"] != nil,
                inMemoryRequested: inMemoryRequested,
                wantsSync: defaults.object(forKey: syncEnabledKey) as? Bool ?? true
            )
        }
    }

    /// Which store this launch opens.
    public enum Plan: Equatable, Sendable {
        /// Tests: a fresh in-memory store, never synced.
        case inMemory
        /// The real store on disk, synced with iCloud or not.
        case onDisk(syncs: Bool)
    }

    /// Tests always get an in-memory store; everyone else the real one.
    public static func plan(for context: LaunchContext) -> Plan {
        if context.isUnitTestHost || context.inMemoryRequested { return .inMemory }
        return .onDisk(syncs: context.wantsSync)
    }

    // MARK: - Opening

    /// Whether this launch is syncing, and if not, why.
    public enum SyncStatus: Equatable, Sendable {
        case syncing
        case turnedOff
        case runningTests
        /// iCloud couldn't open the store, so the app is using this device's copy only.
        case unavailable(reason: String)
    }

    /// Why the store couldn't open.
    public enum Failure: Error, Equatable, Sendable {
        /// The App Group container isn't available (a signing or provisioning problem).
        case noAppGroupContainer
        /// The file exists but couldn't be opened (for example a failed migration).
        case couldNotOpen(reason: String)
    }

    public enum OpenResult: Sendable {
        case ready(ModelContainer, SyncStatus)
        case failed(Failure)

        /// The open store's container, or nil when it failed to open.
        public var container: ModelContainer? {
            if case .ready(let container, _) = self { return container }
            return nil
        }
    }

    /// Opens the store for `context`. On disk, a store that won't open with iCloud is opened
    /// without it (the status says why); a store that won't open at all fails, so the app can
    /// say so instead of quietly running on an empty store.
    public static func open(for context: LaunchContext = .current()) -> OpenResult {
        switch plan(for: context) {
        case .inMemory:
            do {
                return .ready(try makeInMemoryContainer(), .runningTests)
            } catch {
                return .failed(.couldNotOpen(reason: String(describing: error)))
            }
        case .onDisk(let syncs):
            guard let url = storeURL() else {
                AppLog.persistence.error("The App Group container \(appGroupID, privacy: .public) isn't available")
                return .failed(.noAppGroupContainer)
            }
            if syncs {
                do {
                    let container = try makeContainer(at: url, syncs: true)
                    AppLog.persistence.info("Opened the store with iCloud sync")
                    return .ready(container, .syncing)
                } catch {
                    AppLog.persistence.error("iCloud sync couldn't start: \(String(describing: error), privacy: .public)")
                    do {
                        return .ready(try makeContainer(at: url, syncs: false), .unavailable(reason: error.localizedDescription))
                    } catch {
                        AppLog.persistence.fault("The store couldn't open: \(String(describing: error), privacy: .public)")
                        return .failed(.couldNotOpen(reason: error.localizedDescription))
                    }
                }
            }
            do {
                return .ready(try makeContainer(at: url, syncs: false), .turnedOff)
            } catch {
                AppLog.persistence.fault("The store couldn't open: \(String(describing: error), privacy: .public)")
                return .failed(.couldNotOpen(reason: error.localizedDescription))
            }
        }
    }

    /// The store file in the App Group container, creating its folder; `nil` when the App Group
    /// isn't available.
    public static func storeURL(fileManager: FileManager = .default) -> URL? {
        guard let group = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else { return nil }
        let folder = group.appending(path: "Library/Application Support/NorthTrace", directoryHint: .isDirectory)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            AppLog.persistence.error("Couldn't create the store folder: \(String(describing: error), privacy: .public)")
            return nil
        }
        return folder.appending(path: "NorthTrace.store", directoryHint: .notDirectory)
    }

    // MARK: - Containers

    static func makeContainer(at url: URL, syncs: Bool) throws -> ModelContainer {
        let schema = Schema(versionedSchema: NorthTraceSchemaV1.self)
        let configuration = ModelConfiguration(
            schema: schema,
            url: url,
            cloudKitDatabase: syncs ? .private(cloudKitContainerID) : .none
        )
        return try ModelContainer(for: schema, migrationPlan: NorthTraceMigrationPlan.self, configurations: configuration)
    }

    /// A fresh in-memory container, for tests and previews. `.none` is explicit: the default
    /// (`.automatic`) turns CloudKit on whenever the app has an iCloud entitlement.
    public static func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: NorthTraceSchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: NorthTraceMigrationPlan.self, configurations: configuration)
    }
}
