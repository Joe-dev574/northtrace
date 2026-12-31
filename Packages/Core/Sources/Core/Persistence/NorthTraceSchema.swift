//
//  NorthTraceSchema.swift
//  Core
//
//  Phase 2, file 30 (reworked from Helix 1's HelixSchema.swift). NorthTrace starts at version 1
//  with no migration history: Helix's HelixSchemaV1, DevModuleSchema and LegacyLinkRescue were
//  for Helix's own store. Until the iCloud schema is promoted to production (Phase 11), V1 may
//  still change; after that, a change means a new version and a migration stage here.
//

import SwiftData

/// Version 1 of NorthTrace's store: every model in `CoreSchema.models`.
public nonisolated enum NorthTraceSchemaV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    public static var models: [any PersistentModel.Type] { CoreSchema.models }
}

/// The store's migration plan. With CloudKit, migrations must be lightweight: models and
/// fields can be added, never renamed or removed.
public nonisolated enum NorthTraceMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [NorthTraceSchemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}
