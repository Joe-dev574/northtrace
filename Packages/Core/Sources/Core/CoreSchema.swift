//
//  CoreSchema.swift
//  Core
//
//  The one list of NorthTrace's models. Every new @Model is added here, and the store
//  owner (`NorthTraceStore`, through `NorthTraceSchemaV1`) and the tests build their containers
//  from it.
//

import SwiftData

public nonisolated enum CoreSchema {
    /// Every model in the store, leaves first.
    public static let models: [any PersistentModel.Type] = [
        Tag.self,
        Folder.self,
        NoteAttachment.self,
        Note.self,
        UserTask.self,
        Project.self,
        Capture.self,
        Constitution.self,
        DevTask.self,
        BuildPlan.self,
        PlanPhase.self,
        Decision.self,
        IssueLog.self,
        Release.self,
        ReleaseChecklistItem.self,
        ReviewSubmission.self,
    ]

    /// An in-memory container for tests and previews, built like the real store (same versioned
    /// schema). It never touches the real store.
    public static func makeInMemoryContainer() throws -> ModelContainer {
        try NorthTraceStore.makeInMemoryContainer()
    }
}
