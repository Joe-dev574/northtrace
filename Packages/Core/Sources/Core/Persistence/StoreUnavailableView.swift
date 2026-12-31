//
//  StoreUnavailableView.swift
//  Core
//
//  Phase 2, file 30. New: shown in place of the app when `NorthTraceStore.open()` fails. Helix
//  ran on an empty in-memory store instead, so anything typed after a failed open was lost on
//  quit. Shared by the Mac and iPhone/iPad apps.
//

import Design
import SwiftUI

/// Explains that NorthTrace couldn't open its data, without touching the file.
public struct StoreUnavailableView: View {
    private let failure: NorthTraceStore.Failure

    public init(failure: NorthTraceStore.Failure) {
        self.failure = failure
    }

    public var body: some View {
        ContentUnavailableView {
            Label {
                Text("NorthTrace Couldn't Open Your Data", bundle: .module)
            } icon: {
                Image(systemName: "externaldrive.badge.exclamationmark")
            }
        } description: {
            VStack(spacing: Spacing.sm) {
                Text(explanation)
                if let details {
                    Text(details)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .workspaceSurface(.canvas)
    }

    private var explanation: String {
        switch failure {
        case .noAppGroupContainer:
            String(localized: "NorthTrace can't reach the folder where it keeps your data. This usually means the app wasn't installed or signed completely. Delete NorthTrace and install it again; your iCloud data isn't affected.", bundle: .module)
        case .couldNotOpen:
            String(localized: "Your data hasn't been changed or deleted. Quit NorthTrace and open it again. If this keeps happening, keep the details below for support.", bundle: .module)
        }
    }

    private var details: String? {
        guard case .couldNotOpen(let reason) = failure else { return nil }
        return reason
    }
}

#Preview("Couldn't open") {
    StoreUnavailableView(failure: .couldNotOpen(reason: "The model used to open the store is incompatible with the one used to create the store."))
}

#Preview("No App Group") {
    StoreUnavailableView(failure: .noAppGroupContainer)
}
