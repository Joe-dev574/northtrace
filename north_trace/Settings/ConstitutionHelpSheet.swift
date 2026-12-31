//
//  ConstitutionHelpSheet.swift
//  north_trace
//
//  Ported from Helix 1's Views/Settings/ConstitutionHelpSheet.swift (Phase 10, file 107): what
//  a Constitution is and how to write one, opened from the ? in Settings ▸ Constitutions.
//  Changes from Helix:
//  - Says what NorthTrace does now: a plan picks its Constitution under Plan Tree, and Grok
//    reads the Shared one first, then the plan's own or the Default (`get_constitution`).
//    Helix's "Coming soon" box described a picker that already existed, and its "Default can't
//    be renamed" was the bug NorthTrace fixed (the Default is found by its id).
//  - Text styles and the theme's colours; no emoji headings, tinted boxes or fixed sizes. The
//    example is plain monospaced text that can be selected and copied.
//  It matches the help page constitutions.md (Core's Help folder, shown in NorthTrace Help).
//

import Design
import SwiftUI

struct ConstitutionHelpSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Your Constitutions").font(.title2.weight(.semibold))
                    Text("The rules a coding agent follows on your projects. Write them once; Grok reads them every time.")
                        .foregroundStyle(.secondary)
                }
                block("What it is", [
                    "A Constitution is a short, plain description of how one stack works and how you like to work on it. Grok reads it through the NorthTrace connector before working on a build plan, so it stops guessing.",
                    "It isn't documentation. Keep it to the rules someone new would get wrong.",
                ])
                block("The four sections", [
                    "**Tech Stack**: language, frameworks, platforms and build tools.",
                    "**Conventions**: how code is written: naming, layout, which tools to prefer.",
                    "**Preferred Patterns**: the architecture to reach for.",
                    "**Constraints**: hard rules that are never broken.",
                ])
                block("One per stack, one Shared", [
                    "**Default**: always there. Plans that don't pick a Constitution follow it. You can rename it, but not move it to the Trash.",
                    "**Your own**: click + for each stack you work in, for example “Swift and SwiftUI” or “Rust and tokio”. A plan picks one under **Plan Tree** on its page.",
                    "**Shared**: turn on Shared for one Constitution, and it applies to every plan, read first. Use it for rules that hold everywhere, like “explain trade-offs before writing code”.",
                ])
                block("Writing it well", [
                    "**Be brief.** Short lines beat paragraphs; agents follow lists more reliably.",
                    "**Be specific.** “No third-party dependencies” beats “keep dependencies down”.",
                    "**Say why when it matters.** “No Combine: we use async/await everywhere” tells an agent when a rule bends.",
                    "**Leave out the obvious.** “Write good code” adds nothing.",
                ])
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("An example").font(.headline)
                    Text(Self.example)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                        .padding(Spacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: Radius.chip))
                }
            }
            .padding(Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 560, minHeight: 560)
    }

    private func block(_ title: LocalizedStringKey, _ lines: [LocalizedStringKey]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title).font(.headline)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Plain text on purpose: it's meant to be copied and edited.
    private static let example = """
        Tech Stack
        Swift 6, SwiftUI and SwiftData
        macOS 26 and iOS 26, Xcode 27
        No third-party dependencies

        Conventions
        4-space indent; PascalCase types, camelCase members
        Value types over classes where they fit
        Comments say why, not what

        Preferred Patterns
        @Query and @Bindable for SwiftData
        Pure rules in a package, with tests
        .task {} for async work instead of .onAppear

        Constraints
        No force unwraps in library code
        No print(); use OSLog
        """
}
