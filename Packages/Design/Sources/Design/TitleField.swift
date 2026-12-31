//
//  TitleField.swift
//  Design
//
//  Ported from Helix 1's `DevTitleField` in DevUIFoundation.swift (Phase 1, file 8).
//

import SwiftUI

/// The big editable title at the top of a detail screen (plan, issue, decision, release).
///
/// Why the hidden text: in Helix, a plain single-line `TextField` with a large font sometimes
/// reported a height shorter than its text on macOS, so the row below drew over the bottom of
/// the title (issue 833E6AF7, seen at random on any Dev screen). A hidden `Text` in the same
/// font sits behind the field and sets the row's height from SwiftUI's own text measurement,
/// so the title always gets a full line. Re-check on new macOS versions before removing it.
public struct TitleField: View {
    let placeholder: String
    @Binding var text: String
    let font: Font

    public init(_ placeholder: String, text: Binding<String>, font: Font = .title.weight(.bold)) {
        self.placeholder = placeholder
        self._text = text
        self.font = font
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            Text(text.isEmpty ? placeholder : text)
                .font(font)
                .lineLimit(1)
                .hidden()
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .font(font)
                .textFieldStyle(.plain)
        }
    }
}

#Preview {
    @Previewable @State var title = "NorthTrace"
    TitleField("Untitled plan", text: $title)
        .padding()
}
