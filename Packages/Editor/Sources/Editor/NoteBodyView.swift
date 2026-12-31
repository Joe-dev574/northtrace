//
//  NoteBodyView.swift
//  Editor
//
//  Spike 0.5: a rich-text note shown read-only, for the iPhone and iPad (which never edit).
//  Fonts come from the system text styles, so the person's text size applies. The view doesn't
//  scroll on its own; put it in a ScrollView.
//

import Design
import SwiftUI

public struct NoteBodyView: View {
    private let blocks: [NoteBlock]
    private let pictures: NotePictureSource

    public init(text: AttributedString, pictures: NotePictureSource) {
        self.blocks = NoteBodyLayout.blocks(from: text)
        self.pictures = pictures
    }

    public var body: some View {
        LazyVStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(blocks) { block in
                switch block.content {
                case .text(let text, let style):
                    paragraph(text, style: style)
                case .picture(let id):
                    NotePictureBlock(data: pictures.data(id))
                }
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func paragraph(_ text: AttributedString, style: NoteBlockStyle) -> some View {
        let shown = Text(Self.styled(text, as: style))
            .frame(maxWidth: .infinity, alignment: .leading)
        switch style {
        case .quote:
            shown
                .foregroundStyle(.secondary)
                .padding(.leading, Spacing.md)
                .overlay(alignment: .leading) {
                    Rectangle().fill(.tertiary).frame(width: 3)
                }
        case .codeBlock:
            shown
                .padding(Spacing.sm)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: Radius.chip))
        case .body, .title, .heading, .subheading:
            shown
        }
    }

    /// The paragraph with SwiftUI fonts and styles for its stored meaning.
    static func styled(_ text: AttributedString, as style: NoteBlockStyle) -> AttributedString {
        var styled = text
        for run in text.runs {
            let inline = run.inlinePresentationIntent ?? []
            var font: Font = switch style {
            case .title: .title
            case .heading: .title2
            case .subheading: .title3
            case .body, .quote, .codeBlock: .body
            }
            if style.isBoldByStyle || inline.contains(.stronglyEmphasized) { font = font.bold() }
            if inline.contains(.emphasized) { font = font.italic() }
            if style.isMonospacedByStyle || inline.contains(.code) { font = font.monospaced() }
            styled[run.range].font = font
            if inline.contains(.strikethrough) { styled[run.range].strikethroughStyle = .single }
            if let hex = run.highlight, let color = HexColor(hex) {
                styled[run.range].backgroundColor = Color(color).opacity(0.35)
            }
            if run.comment != nil { styled[run.range].underlineStyle = Text.LineStyle(pattern: .dot) }
        }
        return styled
    }
}

/// A picture in a note being read, or a placeholder while it's still on its way from iCloud.
struct NotePictureBlock: View {
    let data: Data?

    var body: some View {
        if let image = data.flatMap(Self.image(from:)) {
            image
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: Radius.chip))
                .accessibilityLabel(Text("Picture", bundle: .module))
        } else {
            Label {
                Text("This picture is still on its way from iCloud.", bundle: .module)
            } icon: {
                Image(systemName: "photo")
            }
            .foregroundStyle(.secondary)
        }
    }

    private static func image(from data: Data) -> Image? {
        #if canImport(UIKit)
        UIImage(data: data).map(Image.init(uiImage:))
        #else
        NSImage(data: data).map(Image.init(nsImage:))
        #endif
    }
}
