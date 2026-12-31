//
//  Release+Notes.swift
//  Core
//
//  Ported from Helix 1's Release.swift (Phase 2, file 27, split): What's New drafting, the
//  timeline headline and the Markdown release notes. Changes from Helix: the notes' headings and
//  labels are translatable, and the release date is passed through a `Date.FormatStyle` so tests
//  can fix the locale.
//

import Foundation

/// Helpers for the public App Store "What's New" text.
public nonisolated enum WhatsNewDraft {
    /// App Store Connect's limit for "What's New in This Version".
    public static let characterLimit = 4_000

    /// One bullet per plan title, in the order given, skipping blank titles.
    public static func draft(fromPlanTitles titles: [String]) -> String {
        titles
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { "• \($0)" }
            .joined(separator: "\n")
    }

    public static func isOverLimit(_ text: String) -> Bool { text.count > characterLimit }
}

extension Release {

    /// The first non-empty line of What's New with its bullet removed: the one-liner in the
    /// project's release timeline.
    public var whatsNewHeadline: String? {
        whatsNew
            .components(separatedBy: .newlines)
            .lazy
            .map { line -> String in
                var text = line.trimmingCharacters(in: .whitespaces)
                for bullet in ["• ", "- ", "* "] where text.hasPrefix(bullet) {
                    text = String(text.dropFirst(bullet.count))
                }
                return text.trimmingCharacters(in: .whitespaces)
            }
            .first { !$0.isEmpty }
    }

    /// Markdown release notes: version, kind, date, What's New, the plans included and
    /// (optionally) the internal notes. For changelogs, pull requests and blog posts.
    public func releaseNotesMarkdown(
        includeInternalNotes: Bool,
        dateStyle: Date.FormatStyle = .dateTime.year().month(.abbreviated).day()
    ) -> String {
        var lines: [String] = []
        let name = project.map { "\($0.title) " } ?? ""
        lines.append("# \(name)\(version)")

        var meta = [kind.displayName, String(localized: "build \(buildNumber)", bundle: .module)]
        if let releasedAt {
            meta.append(String(localized: "released \(releasedAt.formatted(dateStyle))", bundle: .module))
        } else {
            meta.append(status.displayName)
        }
        lines.append("_\(meta.joined(separator: " · "))_")
        lines.append("")

        let whatsNewText = whatsNew.trimmingCharacters(in: .whitespacesAndNewlines)
        if !whatsNewText.isEmpty {
            lines.append("## " + String(localized: "What's New", bundle: .module))
            lines.append(whatsNewText)
            lines.append("")
        }

        let shipped = (plans ?? []).filter { !$0.isInTrash }
        if !shipped.isEmpty {
            lines.append("## " + String(localized: "Build Plans", bundle: .module))
            for plan in shipped.sorted(by: { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) {
                lines.append("- " + (plan.title.isEmpty ? String(localized: "Untitled Plan", bundle: .module) : plan.title))
            }
            lines.append("")
        }

        let notes = internalNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        if includeInternalNotes && !notes.isEmpty {
            lines.append("## " + String(localized: "Internal Notes", bundle: .module))
            lines.append(notes)
            lines.append("")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }
}
