import SwiftUI
import Testing
@testable import Design

struct HexColorTests {

    @Test(arguments: ["#3B82F6", "3B82F6", "#3b82f6", "  #3B82F6\n"])
    func parsesValidHex(_ text: String) {
        #expect(HexColor(text) == HexColor(red: 0x3B, green: 0x82, blue: 0xF6))
    }

    /// Helix accepted these and silently showed blue; NorthTrace rejects them.
    @Test(arguments: ["", "#", "#123", "#3B82F6FF", "ZZZZZZ", "#3B 2F6", "+3B82F6"])
    func rejectsInvalidHex(_ text: String) {
        #expect(HexColor(text) == nil)
    }

    @Test func writesUpperCaseWithHash() {
        #expect(HexColor("#0a0b0c")?.string == "#0A0B0C")
    }

    @Test func colorRoundTripsThroughHexString() {
        #expect(Color(hex: "#B7623E").hexString() == "#B7623E")
    }

    @Test func invalidHexFallsBackToBlue() {
        #expect(Color(hex: "not a colour").hexString() == "#3B82F6")
    }

    @Test func lightDarkColorResolvesForEachScheme() {
        let color = Color(light: "#FFFFFF", dark: "#000000")
        var light = EnvironmentValues()
        light.colorScheme = .light
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        #expect(color.hexString(in: light) == "#FFFFFF")
        #expect(color.hexString(in: dark) == "#000000")
    }
}

struct UserColorPaletteTests {

    @Test func hasEightUniqueColours() {
        #expect(UserColorPalette.colors.count == 8)
        #expect(Set(UserColorPalette.colors.map(\.hex)).count == 8)
        #expect(Set(UserColorPalette.colors.map(\.name)).count == 8)
    }

    @Test func defaultIsBlue() {
        #expect(UserColorPalette.defaultColor.string == "#3B82F6")
    }
}
