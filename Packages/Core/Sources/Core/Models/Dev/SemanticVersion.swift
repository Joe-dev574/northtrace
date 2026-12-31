//
//  SemanticVersion.swift
//  Core
//
//  Ported from Helix 1's Release.swift (Phase 2, file 27, split). Unchanged rule.
//

import Foundation

/// A lenient "major.minor.patch" version: missing or non-numeric parts count as 0, so "1.2" equals
/// "1.2.0" and "2.0 beta" reads as 2.0.
public nonisolated struct SemanticVersion: Comparable, CustomStringConvertible, Sendable {
    public let components: [Int]

    public init(_ string: String) {
        let parts = string
            .trimmingCharacters(in: .whitespaces)
            .split(separator: ".")
            .map { part in Int(part.prefix(while: \.isNumber)) ?? 0 }
        components = parts.isEmpty ? [0] : parts
    }

    private init(components: [Int]) { self.components = components }

    private func part(_ index: Int) -> Int { index < components.count ? components[index] : 0 }

    public var description: String { components.map(String.init).joined(separator: ".") }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        (0..<max(lhs.components.count, rhs.components.count)).allSatisfy { lhs.part($0) == rhs.part($0) }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        for index in 0..<max(lhs.components.count, rhs.components.count) where lhs.part(index) != rhs.part(index) {
            return lhs.part(index) < rhs.part(index)
        }
        return false
    }

    /// The next version after this one for a release of `kind`: Hotfix bumps the patch, Update
    /// the minor (patch reset), and First Release is 1.0.
    public func bumped(for kind: ReleaseKind) -> SemanticVersion {
        switch kind {
        case .firstRelease: SemanticVersion(components: [1, 0])
        case .update:       SemanticVersion(components: [part(0), part(1) + 1, 0])
        case .hotfix:       SemanticVersion(components: [part(0), part(1), part(2) + 1])
        }
    }

    /// The suggested version for a new release, given a project's existing versions.
    public static func suggested(after existing: [String], kind: ReleaseKind) -> String {
        guard let latest = existing.map(SemanticVersion.init).max() else { return "1.0" }
        return latest.bumped(for: kind == .firstRelease ? .update : kind).description
    }
}
