//
//  ColorExtensions.swift
//  Design
//
//  Ported from Helix 1's ColorExtensions.swift (Phase 1, file 3).
//
//  Hex colours and light/dark colours for every theme. Changes from Helix:
//  - One strict hex parser (`HexColor`) instead of three copies (Color, NSColor, UIColor).
//  - Color → hex goes through `Color.resolve(in:)`, which works for any colour. Helix's
//    `toHexString` read `cgColor.components` and crashed on grey (two-component) colours.
//  - The tag/folder/project colour choices moved to `UserColorPalette`.
//

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// An sRGB colour written as `#RRGGBB`. Pure and `Sendable`, so models and rules can use it.
public nonisolated struct HexColor: Hashable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    /// Blue `#3B82F6`, used when a stored string isn't a valid colour.
    public static let fallback = HexColor(red: 0x3B, green: 0x82, blue: 0xF6)

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Accepts `#RRGGBB` or `RRGGBB` (any case, surrounding spaces ignored).
    /// Returns `nil` for anything else, so callers can reject bad input instead of
    /// silently turning it blue as Helix did.
    public init?(_ string: String) {
        var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, text.allSatisfy(\.isHexDigit), let value = UInt32(text, radix: 16) else {
            return nil
        }
        self.init(red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    /// `#RRGGBB` in upper case, the form NorthTrace stores.
    public var string: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    var redFraction: Double { Double(red) / 255 }
    var greenFraction: Double { Double(green) / 255 }
    var blueFraction: Double { Double(blue) / 255 }
}

extension Color {

    // MARK: - Semantic colours

    /// "Attention / caution / in progress" accent (Helix's `helixAttention`): a deep bronze-rust
    /// that stays readable on light surfaces and warms up on dark ones. Retune both hexes here
    /// to change every warning, status and flagged control at once.
    public nonisolated static let attention = Color(light: "#B7623E", dark: "#D18A62")

    /// "Danger / urgent" accent: an urgent task, a destructive state. A deep red that keeps
    /// contrast on light surfaces and softens on dark ones (Phase 6, file 75; Helix used the
    /// system red for urgent tasks and overdue dates).
    public nonisolated static let danger = Color(light: "#C0392B", dark: "#F0705F")

    // MARK: - Hex

    /// A colour from a stored hex string. Invalid strings fall back to `HexColor.fallback`;
    /// validate user input with `HexColor(_:)` before saving it.
    public nonisolated init(hex: String) {
        self.init(HexColor(hex) ?? .fallback)
    }

    public nonisolated init(_ hex: HexColor) {
        self.init(.sRGB, red: hex.redFraction, green: hex.greenFraction, blue: hex.blueFraction)
    }

    /// A colour that follows the system appearance: `light` in light mode, `dark` in dark mode.
    /// Powers the theme palettes without passing `colorScheme` through every view.
    public nonisolated init(light: String, dark: String) {
        // Parse once, outside the provider; HexColor is Sendable, so the closure can capture it.
        let light = HexColor(light) ?? .fallback
        let dark = HexColor(dark) ?? .fallback
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(isDark ? dark : light)
        })
        #else
        self.init(uiColor: UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
        #endif
    }

    /// The colour as `#RRGGBB`, resolved in `environment` (so a light/dark colour gives the
    /// variant for that environment's colour scheme). Components outside 0–1 are clamped.
    public func hexString(in environment: EnvironmentValues = EnvironmentValues()) -> String {
        let resolved = resolve(in: environment)
        func byte(_ component: Float) -> UInt8 {
            UInt8((min(max(component, 0), 1) * 255).rounded())
        }
        return HexColor(red: byte(resolved.red), green: byte(resolved.green), blue: byte(resolved.blue)).string
    }
}

/// Lets dot shorthand work where a `ShapeStyle` is expected: `.foregroundStyle(.attention)`.
extension ShapeStyle where Self == Color {
    public nonisolated static var attention: Color { .attention }
    public nonisolated static var danger: Color { .danger }
}

#if os(macOS)
private extension NSColor {
    nonisolated convenience init(_ hex: HexColor) {
        self.init(srgbRed: hex.redFraction, green: hex.greenFraction, blue: hex.blueFraction, alpha: 1)
    }
}
#else
private extension UIColor {
    nonisolated convenience init(_ hex: HexColor) {
        self.init(red: hex.redFraction, green: hex.greenFraction, blue: hex.blueFraction, alpha: 1)
    }
}
#endif
