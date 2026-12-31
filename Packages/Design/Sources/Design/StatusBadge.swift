//
//  StatusBadge.swift
//  Design
//
//  Ported from Helix 1's `HelixStatusBadge` in DevUIFoundation.swift (Phase 1, file 8).
//

import SwiftUI

/// A tinted capsule for a short state label: the status of a plan, issue, decision or
/// release, or any similar one-word state.
///
/// The caller's `tint` colours both the label and a faint fill behind it.
public struct StatusBadge: View {

    public enum Size: Sendable {
        /// Row-level chips in lists.
        case inline
        /// Detail-screen headers.
        case prominent

        var font: Font {
            switch self {
            case .inline:    .caption.weight(.semibold)
            case .prominent: .footnote.weight(.semibold)
            }
        }

        var horizontalPadding: CGFloat {
            switch self {
            case .inline:    8
            case .prominent: 10
            }
        }

        var verticalPadding: CGFloat {
            switch self {
            case .inline:    4
            case .prominent: 5
            }
        }

        /// Prominent badges sit at 0.20 so they read as the main signal on a header;
        /// inline badges stay at 0.15 to blend into denser rows.
        var backgroundOpacity: Double {
            switch self {
            case .inline:    0.15
            case .prominent: 0.20
            }
        }
    }

    /// Short label, for example "Building" or "Critical".
    let text: String
    /// Optional SF Symbol shown before the text.
    let systemImage: String?
    /// Colour for both the label and the background tint.
    let tint: Color
    let size: Size

    public init(_ text: String, systemImage: String? = nil, tint: Color, size: Size = .inline) {
        self.text = text
        self.systemImage = systemImage
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        HStack(spacing: Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(size.font)
        .padding(.horizontal, size.horizontalPadding)
        .padding(.vertical, size.verticalPadding)
        .background(tint.opacity(size.backgroundOpacity), in: Capsule())
        .foregroundStyle(tint)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.sm) {
        StatusBadge("Building", systemImage: "hammer", tint: .blue)
        StatusBadge("Paused", tint: .attention, size: .prominent)
    }
    .padding()
}
