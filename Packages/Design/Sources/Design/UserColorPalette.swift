//
//  UserColorPalette.swift
//  Design
//
//  The colours people can pick for tags, folders and projects. In Helix this was
//  `Tag.palette` in ColorExtensions.swift; it lives here so it doesn't depend on a model.
//

/// One colour choice in a picker.
public nonisolated struct PaletteColor: Hashable, Sendable, Identifiable {
    public let name: String
    public let hex: HexColor
    public var id: HexColor { hex }
}

public nonisolated enum UserColorPalette {

    /// Shown in pickers, in this order. Stored values are the hex strings, so changing a name
    /// is safe; changing a hex changes what existing items show.
    public static let colors: [PaletteColor] = [
        PaletteColor(name: "Blue", hex: HexColor(red: 0x3B, green: 0x82, blue: 0xF6)),
        PaletteColor(name: "Red", hex: HexColor(red: 0xEF, green: 0x44, blue: 0x44)),
        PaletteColor(name: "Green", hex: HexColor(red: 0x10, green: 0xB9, blue: 0x81)),
        PaletteColor(name: "Amber", hex: HexColor(red: 0xF5, green: 0x9E, blue: 0x0B)),
        PaletteColor(name: "Violet", hex: HexColor(red: 0x8B, green: 0x5C, blue: 0xF6)),
        PaletteColor(name: "Pink", hex: HexColor(red: 0xEC, green: 0x48, blue: 0x99)),
        PaletteColor(name: "Cyan", hex: HexColor(red: 0x06, green: 0xB6, blue: 0xD4)),
        PaletteColor(name: "Orange", hex: HexColor(red: 0xF9, green: 0x73, blue: 0x16)),
    ]

    /// The colour new tags, folders and projects start with (blue).
    public static let defaultColor = colors[0].hex
}
