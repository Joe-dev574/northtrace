//
//  OnboardingView.swift
//  north_trace
//
//  Ported from Helix 1's Views/Onboarding/OnboardingView.swift (Phase 10, file 109): the
//  Welcome to NorthTrace tour, a few pages about the app's main areas. It opens once, the
//  first time a main window appears on a Mac (`OnboardingPresenter`), and again from
//  Help ▸ Welcome to NorthTrace. The words are in `OnboardingPages`. Changes from Helix:
//  - Its own window instead of a sheet on the main window, so the Help menu can reopen it and
//    it never covers the work. It's marked seen when it opens, so a second window at launch
//    doesn't show it twice. Helix shipped a line forcing it on every launch ("remove before
//    App Store submission"); here the Help menu reopens it, in every build.
//  - Semantic text styles and the theme's accent; Helix used 30- and 44-point fonts, a
//    colour per page, white on colour, and a fixed 640×620 frame.
//  - Pages change without sliding when Reduce Motion is on, and the page dots are one
//    accessible "Page 2 of 5" element.
//  - The first and last pages show NorthTrace's icon (Design's `NorthTraceIconImage`), as Helix's
//    first page showed its own; the topic pages keep their symbols.
//  Dropped: the empty `requestPermissions()` placeholder (each feature asks when it's first
//  used) and the unused EventKit import.
//

import Design
import SwiftUI

struct OnboardingView: View {
    /// Set once the tour has opened on this Mac (per device, not synced).
    static let seenKey = "hasSeenOnboarding"

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0

    private let pages = OnboardingPage.all
    private var theme: WorkspaceTheme { WorkspaceTheme(storedValue: storedTheme) }
    private var isLast: Bool { page == pages.count - 1 }

    var body: some View {
        VStack(spacing: Spacing.lg) {
            pageContent(pages[page])
                .id(page)
                .transition(reduceMotion ? .opacity : .push(from: .trailing))
                .frame(maxHeight: .infinity)

            pageDots

            HStack {
                if page > 0 {
                    Button("Back", systemImage: "chevron.left") { go(to: page - 1) }
                }
                Spacer()
                if !isLast {
                    Button("Skip") { go(to: pages.count - 1) }
                }
                Button(isLast ? "Get Started" : "Continue") {
                    if isLast { dismissWindow(id: SceneID.welcome) } else { go(to: page + 1) }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Spacing.xl)
        .frame(minWidth: 520, idealWidth: 600, minHeight: 520, idealHeight: 580)
        .workspaceSurface(.detail)
        .tint(theme.tint)
    }

    private func go(to index: Int) {
        withAnimation(reduceMotion ? nil : .smooth) { page = index }
    }

    /// NorthTrace's icon on the pages about the app, the page's symbol on the others.
    @ViewBuilder
    private func badge(_ page: OnboardingPage) -> some View {
        if page.showsAppIcon {
            NorthTraceIconImage()
        } else {
            Image(systemName: page.icon)
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(theme.tint)
                .padding(Spacing.lg)
                .background(theme.tint.opacity(0.14), in: .circle)
        }
    }

    private func pageContent(_ page: OnboardingPage) -> some View {
        VStack(spacing: Spacing.lg) {
            badge(page)
                .accessibilityHidden(true)

            VStack(spacing: Spacing.sm) {
                Text(page.title)
                    .font(.largeTitle.bold())
                Text(page.subtitle)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: Spacing.md) {
                ForEach(page.points) { point in
                    Label {
                        Text(point.text)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: point.icon)
                            .foregroundStyle(theme.tint)
                    }
                }
            }
            .frame(maxWidth: 460, alignment: .leading)
            .padding(Spacing.md)
            .cardStyle(theme)
        }
    }

    private var pageDots: some View {
        HStack(spacing: Spacing.xs + 2) {
            ForEach(pages.indices, id: \.self) { index in
                Capsule()
                    .fill(index == page ? AnyShapeStyle(theme.tint) : AnyShapeStyle(.quaternary))
                    .frame(width: index == page ? 24 : 8, height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Page \(page + 1) of \(pages.count)"))
    }
}
