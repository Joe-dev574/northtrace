import SwiftUI
import Testing
@testable import Design

struct WorkspaceThemeTests {

    /// Raw values are saved in UserDefaults; renaming one would silently reset people's choice.
    @Test func storedRawValuesNeverChange() {
        #expect(WorkspaceTheme.allCases.map(\.rawValue) == [
            "xcode", "github", "one", "solarized", "dracula", "nord", "tokyoNight", "catppuccin",
        ])
        #expect(WorkspaceTheme.storageKey == "workspaceTheme")
    }

    @Test func unknownOrMissingStoredValueFallsBackToXcode() {
        #expect(WorkspaceTheme(storedValue: nil) == .xcode)
        #expect(WorkspaceTheme(storedValue: "alpha") == .xcode)   // a Helix-era name
        #expect(WorkspaceTheme(storedValue: "nord") == .nord)
    }

    @Test func titlesAreUniqueAndFilledIn() {
        let titles = WorkspaceTheme.allCases.map(\.title)
        #expect(Set(titles).count == titles.count)
        #expect(WorkspaceTheme.allCases.allSatisfy { !$0.subtitle.isEmpty && !$0.ideName.isEmpty })
    }

    /// An invalid hex would quietly render as fallback blue.
    @Test(arguments: WorkspaceTheme.allCases)
    func everyPaletteColourIsValidHex(_ theme: WorkspaceTheme) {
        for hex in theme.lightPalette.allHexes + theme.darkPalette.allHexes {
            #expect(HexColor(hex) != nil, "\(theme.title): \(hex)")
        }
    }

    @Test(arguments: WorkspaceTheme.allCases)
    func surfaceColoursFollowTheAppearance(_ theme: WorkspaceTheme) {
        var light = EnvironmentValues()
        light.colorScheme = .light
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        for role in WorkspaceSurfaceRole.allCases {
            let key = theme.paletteKey(for: role)
            #expect(theme.surfaceColor(role).hexString(in: light) == theme.lightPalette[keyPath: key])
            #expect(theme.surfaceColor(role).hexString(in: dark) == theme.darkPalette[keyPath: key])
        }
    }
}

struct WorkspaceSurfaceRoleTests {

    @Test func titlesAreUnique() {
        let titles = WorkspaceSurfaceRole.allCases.map(\.title)
        #expect(Set(titles).count == titles.count)
    }

    /// WCAG AA on every surface, in both appearances: text and secondary text 4.5:1, the
    /// accent 3:1 (Phase 11 accessibility pass).
    @Test(arguments: WorkspaceTheme.allCases)
    func textAndAccentsMeetContrast(_ theme: WorkspaceTheme) {
        for (palette, mode) in [(theme.lightPalette, "light"), (theme.darkPalette, "dark")] {
            for surface in [palette.canvas, palette.sidebar, palette.card, palette.chrome] {
                for (colour, needed, name) in [(palette.text, 4.5, "text"), (palette.text2, 4.5, "text2"),
                                               (palette.tint, 3.0, "tint")] {
                    let ratio = Self.contrast(colour, surface)
                    #expect(ratio >= needed, "\(theme.title) \(mode): \(name) \(colour) on \(surface) is \(ratio)")
                }
            }
        }
    }

    /// The WCAG contrast ratio of two `#RRGGBB` colours.
    private static func contrast(_ first: String, _ second: String) -> Double {
        func luminance(_ hex: String) -> Double {
            let digits = Array(hex.dropFirst())
            let channels = stride(from: 0, to: 6, by: 2).map { index -> Double in
                let value = Double(Int(String(digits[index...index + 1]), radix: 16) ?? 0) / 255
                return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        }
        let (a, b) = (luminance(first), luminance(second))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

