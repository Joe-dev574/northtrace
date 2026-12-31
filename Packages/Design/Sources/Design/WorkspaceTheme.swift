//
//  WorkspaceTheme.swift
//  Design
//
//  Ported from Helix 1 (Phase 1, file 5). Changes from Helix:
//  - No `fromLegacyRawValue` (NorthTrace has no old theme names); `init(storedValue:)` falls
//    back to Xcode for anything unknown.
//  - No `preferredColorScheme` (it was always nil; NorthTrace never forces a scheme).
//  - No sidebar text-colour aliases or preview tuples; the palettes are public instead.
//  - Text and accents meet WCAG AA on every surface (Phase 11 accessibility pass): text and
//    secondary text 4.5:1, the accent 3:1, against canvas, sidebar, card and chrome. Where a
//    theme's published colour fell short (Solarized, Tokyo Night, Catppuccin and One light,
//    One and Solarized dark, and a few accents and Xcode's secondary grey), it was moved the
//    smallest step darker (light) or lighter (dark) on its own hue. `WorkspaceThemeTests`
//    checks every pair. The tertiary colour is only for placeholders and decoration.
//

import SwiftUI

/// The visual themes: faithful light + dark versions of popular editor themes, using each
/// theme's published palette (backgrounds, text, accent) rather than a shared grey with a new
/// accent. Every colour is `Color(light:dark:)`, so the system appearance picks the variant.
public nonisolated enum WorkspaceTheme: String, CaseIterable, Identifiable, Sendable {
    // Raw values are saved in UserDefaults (`storageKey`). Never rename them;
    // WorkspaceThemeTests locks them.

    /// Xcode Default (Light) / Default (Dark) — the default.
    case xcode
    /// GitHub Light / GitHub Dark.
    case github
    /// Atom One Light / One Dark.
    case one
    /// Solarized Light / Dark.
    case solarized
    /// Alucard / Dracula.
    case dracula
    /// Nord Snow Storm / Polar Night.
    case nord
    /// Tokyo Night Day / Night.
    case tokyoNight
    /// Catppuccin Latte / Mocha.
    case catppuccin

    /// The UserDefaults / `@AppStorage` key holding the chosen theme's raw value.
    public static let storageKey = "workspaceTheme"

    public static let defaultTheme = WorkspaceTheme.xcode

    /// The theme for a saved value; anything unknown (or missing) gives the default.
    public init(storedValue: String?) {
        self = storedValue.flatMap(WorkspaceTheme.init(rawValue:)) ?? .defaultTheme
    }

    public var id: String { rawValue }

    // MARK: - Titles & Copy

    public var title: String {
        switch self {
        case .xcode:      String(localized: "Xcode", bundle: .module)
        case .github:     String(localized: "GitHub", bundle: .module)
        case .one:        String(localized: "One", bundle: .module)
        case .solarized:  String(localized: "Solarized", bundle: .module)
        case .dracula:    String(localized: "Dracula", bundle: .module)
        case .nord:       String(localized: "Nord", bundle: .module)
        case .tokyoNight: String(localized: "Tokyo Night", bundle: .module)
        case .catppuccin: String(localized: "Catppuccin", bundle: .module)
        }
    }

    /// The light / dark variant names, shown as a helper line on the theme cards.
    public var ideName: String {
        switch self {
        case .xcode:      String(localized: "Default Light · Default Dark", bundle: .module)
        case .github:     String(localized: "GitHub Light · GitHub Dark", bundle: .module)
        case .one:        String(localized: "One Light · One Dark", bundle: .module)
        case .solarized:  String(localized: "Solarized Light · Solarized Dark", bundle: .module)
        case .dracula:    String(localized: "Alucard · Dracula", bundle: .module)
        case .nord:       String(localized: "Snow Storm · Polar Night", bundle: .module)
        case .tokyoNight: String(localized: "Tokyo Night Day · Tokyo Night", bundle: .module)
        case .catppuccin: String(localized: "Latte · Mocha", bundle: .module)
        }
    }

    public var subtitle: String {
        switch self {
        case .xcode:      String(localized: "Clean white and charcoal with Apple's system blue — feels native.", bundle: .module)
        case .github:     String(localized: "Crisp white and deep navy, as on github.com.", bundle: .module)
        case .one:        String(localized: "Atom's balanced soft greys with a calm blue.", bundle: .module)
        case .solarized:  String(localized: "Warm cream and deep teal, tuned for long reading.", bundle: .module)
        case .dracula:    String(localized: "Purple-grey night with vivid purple accents.", bundle: .module)
        case .nord:       String(localized: "Arctic slate and frost blue; muted and orderly.", bundle: .module)
        case .tokyoNight: String(localized: "Deep indigo nights with a soft periwinkle glow.", bundle: .module)
        case .catppuccin: String(localized: "Soothing pastel latte and mocha with mauve.", bundle: .module)
        }
    }

    // MARK: - Palette

    /// One theme's colours for one appearance, as `#RRGGBB` strings.
    public struct Palette: Sendable {
        public let canvas, sidebar, chrome, card: String
        public let text, text2, text3, stroke, tint: String

        /// Every colour in the palette, for checks and previews.
        public var allHexes: [String] { [canvas, sidebar, chrome, card, text, text2, text3, stroke, tint] }
    }

    public var lightPalette: Palette {
        switch self {
        case .xcode:      Palette(canvas: "#FFFFFF", sidebar: "#F3F3F5", chrome: "#E4E4E8", card: "#F7F7F9",
                                  text: "#1D1D1F", text2: "#66666B", text3: "#8E8E93", stroke: "#D2D2D7", tint: "#007AFF")
        case .github:     Palette(canvas: "#FFFFFF", sidebar: "#F6F8FA", chrome: "#EAEEF2", card: "#F6F8FA",
                                  text: "#1F2328", text2: "#59636E", text3: "#818B98", stroke: "#D1D9E0", tint: "#0969DA")
        case .one:        Palette(canvas: "#FAFAFA", sidebar: "#F0F0F1", chrome: "#E5E5E6", card: "#FFFFFF",
                                  text: "#383A42", text2: "#636670", text3: "#A0A1A7", stroke: "#DBDBDC", tint: "#4078F2")
        case .solarized:  Palette(canvas: "#FDF6E3", sidebar: "#EEE8D5", chrome: "#E4DDC8", card: "#F7F0DC",
                                  text: "#51656C", text2: "#52646A", text3: "#93A1A1", stroke: "#DDD6C1", tint: "#2483C5")
        case .dracula:    Palette(canvas: "#FFFBEB", sidebar: "#F2EDD7", chrome: "#E9E3CC", card: "#FFFDF4",
                                  text: "#1F1F1F", text2: "#635D97", text3: "#8A85B5", stroke: "#DDD7BF", tint: "#644AC9")
        case .nord:       Palette(canvas: "#ECEFF4", sidebar: "#E5E9F0", chrome: "#D8DEE9", card: "#F2F4F8",
                                  text: "#2E3440", text2: "#4C566A", text3: "#7B88A1", stroke: "#CBD2DE", tint: "#5D80AA")
        case .tokyoNight: Palette(canvas: "#E1E2E7", sidebar: "#D5D6DB", chrome: "#C4C8DA", card: "#E9E9ED",
                                  text: "#343B58", text2: "#46527F", text3: "#848CB5", stroke: "#C4C8DA", tint: "#286ECD")
        case .catppuccin: Palette(canvas: "#EFF1F5", sidebar: "#E6E9EF", chrome: "#DCE0E8", card: "#F7F8FB",
                                  text: "#4C4F69", text2: "#5F6275", text3: "#9CA0B0", stroke: "#CCD0DA", tint: "#8839EF")
        }
    }

    public var darkPalette: Palette {
        switch self {
        case .xcode:      Palette(canvas: "#1F1F24", sidebar: "#26262B", chrome: "#303036", card: "#2A2A30",
                                  text: "#DFDFE0", text2: "#A0A0A8", text3: "#6C6C75", stroke: "#3A3A40", tint: "#0A84FF")
        case .github:     Palette(canvas: "#0D1117", sidebar: "#161B22", chrome: "#21262D", card: "#161B22",
                                  text: "#E6EDF3", text2: "#8D96A0", text3: "#6E7681", stroke: "#30363D", tint: "#4493F8")
        case .one:        Palette(canvas: "#282C34", sidebar: "#21252B", chrome: "#2C313A", card: "#2C313A",
                                  text: "#ABB2BF", text2: "#9398A0", text3: "#5C6370", stroke: "#3E4451", tint: "#61AFEF")
        case .solarized:  Palette(canvas: "#002B36", sidebar: "#073642", chrome: "#0A3D4A", card: "#073642",
                                  text: "#95A3A3", text2: "#94A3A5", text3: "#586E75", stroke: "#124552", tint: "#268BD2")
        case .dracula:    Palette(canvas: "#282A36", sidebar: "#21222C", chrome: "#343746", card: "#313341",
                                  text: "#F8F8F2", text2: "#B6B9C8", text3: "#6272A4", stroke: "#44475A", tint: "#BD93F9")
        case .nord:       Palette(canvas: "#2E3440", sidebar: "#292E39", chrome: "#3B4252", card: "#3B4252",
                                  text: "#ECEFF4", text2: "#D8DEE9", text3: "#8C96A8", stroke: "#434C5E", tint: "#88C0D0")
        case .tokyoNight: Palette(canvas: "#1A1B26", sidebar: "#16161E", chrome: "#1F2335", card: "#24283B",
                                  text: "#C0CAF5", text2: "#A9B1D6", text3: "#737AA2", stroke: "#292E42", tint: "#7AA2F7")
        case .catppuccin: Palette(canvas: "#1E1E2E", sidebar: "#181825", chrome: "#11111B", card: "#313244",
                                  text: "#CDD6F4", text2: "#A6ADC8", text3: "#7F849C", stroke: "#45475A", tint: "#CBA6F7")
        }
    }

    private func color(_ key: KeyPath<Palette, String>) -> Color {
        Color(light: lightPalette[keyPath: key], dark: darkPalette[keyPath: key])
    }

    // MARK: - Accent

    /// Tint for interactive controls and highlights: each theme's own accent in each appearance.
    public var tint: Color { color(\.tint) }

    // MARK: - Card Chrome

    public var cardShadowColor: Color {
        switch self {
        case .dracula, .tokyoNight, .catppuccin, .github:
            // Deepest dark canvases get a slightly stronger shadow so cards still read.
            Color.black.opacity(0.36)
        default:
            Color.black.opacity(0.30)
        }
    }

    public var cardShadowRadius: CGFloat { 1.5 }
    public var cardShadowY: CGFloat { 0.5 }
    /// The same hairline in every theme.
    public var strokeWidth: CGFloat { 0.5 }

    // MARK: - Surface Colors

    /// Background for a window layer: the editor background for canvas / detail / rows, the
    /// side-panel colour for sidebar and lists, the toolbar colour for chrome, and a raised
    /// panel colour for cards and floating panels.
    public func surfaceColor(_ role: WorkspaceSurfaceRole) -> Color {
        color(paletteKey(for: role))
    }

    /// Which palette entry a role uses (kept separate so tests can check the mapping).
    func paletteKey(for role: WorkspaceSurfaceRole) -> KeyPath<Palette, String> {
        switch role {
        case .canvas, .detail, .row: \.canvas
        case .sidebar, .list:        \.sidebar
        case .chrome:                \.chrome
        case .elevated, .card:       \.card
        }
    }

    // MARK: - Text and Borders

    public var primaryTextColor: Color { color(\.text) }
    public var secondaryTextColor: Color { color(\.text2) }
    public var tertiaryTextColor: Color { color(\.text3) }
    public var strokeColor: Color { color(\.stroke) }
}
