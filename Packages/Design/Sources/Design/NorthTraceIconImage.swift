//
//  NorthTraceIconImage.swift
//  Design
//
//  NorthTrace's own icon as a picture inside a screen (Phase 10): the Welcome tour on the Mac
//  and the Get Premium screen on iPhone and iPad. One 1024-point image in Design's
//  `Media.xcassets`, shared by both apps; the app icon itself (`AppIcon`) can't be drawn in a
//  view. It grows with the person's text size, like the symbols beside it.
//

import SwiftUI

public struct NorthTraceIconImage: View {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 96

    /// - Parameter size: the size at the default text size.
    public init(size: CGFloat = 96) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
    }

    public var body: some View {
        Image("NorthTraceIcon", bundle: .module)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: size * 0.22, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: Spacing.sm, y: Spacing.xs)
            .accessibilityHidden(true)
    }
}
