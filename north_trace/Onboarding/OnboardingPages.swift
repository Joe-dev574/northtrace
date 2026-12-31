//
//  OnboardingPages.swift
//  north_trace
//
//  What the Welcome to NorthTrace tour says (Phase 10, file 109), split from Helix 1's
//  Views/Onboarding/OnboardingView.swift. Five pages of three short points each, describing
//  what NorthTrace does now (the help pages in Core's Help folder are the reference). Changes from
//  Helix's copy:
//  - Dropped what NorthTrace doesn't have: Calendar events, Focus filters, the Meeting,
//    Update and Daily templates, End of Day, the .helix archive and "an iOS companion is in
//    development".
//  - Corrected what NorthTrace does differently: it syncs through the person's iCloud
//    (Helix said data never leaves the Mac), only tasks you choose go to Reminders and sync
//    is off until it's turned on (Helix said every task with a due date syncs), and a [[link]]
//    finds a note by its title (Helix said it creates a missing note).
//  - Each page uses the theme's accent; Helix gave each its own hard-coded colour.
//  When the iPhone and iPad apps arrive (Phases 10b and 10c), add their page here.
//

import SwiftUI

struct OnboardingPage: Identifiable {
    struct Point: Identifiable {
        let icon: String
        let text: LocalizedStringResource
        var id: String { icon }
    }

    let icon: String
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource
    /// Shows NorthTrace's own icon (`NorthTraceIconImage`) in place of `icon`: the first and
    /// last pages, which are about the app itself.
    var showsAppIcon = false
    let points: [Point]
    var id: String { icon }

    static let all: [OnboardingPage] = [
        OnboardingPage(
            icon: "location.north.line",
            title: "Welcome to NorthTrace",
            subtitle: "Your notes, tasks and projects in one place, linked together.",
            showsAppIcon: true,
            points: [
                Point(icon: "folder", text: "File notes and tasks in folders and projects. A project's page shows everything that belongs to it."),
                Point(icon: "icloud", text: "NorthTrace syncs through your own iCloud account. It has no servers of its own."),
                Point(icon: "arrow.uturn.backward", text: "Edit ▸ Undo takes back any change, and the Trash keeps what you delete for 7 days."),
            ]),
        OnboardingPage(
            icon: "note.text",
            title: "Notes",
            subtitle: "Write rich text with pictures, or plain Markdown styled as you type.",
            points: [
                Point(icon: "photo", text: "Compose notes are like a letter: headings, lists, checklists and pictures you paste or drop in."),
                Point(icon: "link", text: "Type [[ and part of a note's title to link to it. The link keeps working when you rename the note."),
                Point(icon: "text.badge.checkmark", text: "Write a line like >tomorrow call Sam and NorthTrace offers to make it a task. Nothing is made until you say so."),
            ]),
        OnboardingPage(
            icon: "checklist",
            title: "Tasks",
            subtitle: "Due dates in your own words, and lists that show what needs you.",
            points: [
                Point(icon: "calendar", text: "Type a due date the way you'd say it: \"tomorrow\", \"friday 3pm\", \"in 3 days\"."),
                Point(icon: "list.bullet", text: "All Tasks, Upcoming (the next 7 days), Overdue and Flagged show your tasks at a glance."),
                Point(icon: "arrow.triangle.2.circlepath", text: "Send the tasks you choose to Apple Reminders. It's off until you turn it on in Settings ▸ Reminders."),
            ]),
        OnboardingPage(
            icon: "sun.max",
            title: "Today, and finding anything",
            subtitle: "Start the day on one screen, and get anywhere from the keyboard.",
            points: [
                Point(icon: "sun.max", text: "Today shows what's due and what's overdue, and opens Today's Note, a fresh note for each day."),
                Point(icon: "command", text: "Press ⌘K to go to any note, task, project or action by typing a few letters."),
                Point(icon: "magnifyingglass", text: "Search looks through the titles and words of every note and task."),
            ]),
        OnboardingPage(
            icon: "sparkles",
            title: "You're ready",
            subtitle: "A few more things, whenever you want them.",
            showsAppIcon: true,
            points: [
                Point(icon: "hammer", text: "If you build software, the Dev module keeps build plans, issues, decisions and releases. It's optional: skip it if you don't."),
                Point(icon: "bubble.left.and.text.bubble.right", text: "Grok can read and help with your work through Settings ▸ Grok. It's optional, stays on this Mac, and is off until you turn it on."),
                Point(icon: "paintpalette", text: "Pick one of eight themes in Settings ▸ Appearance. Choose Help ▸ Welcome to NorthTrace to see this tour again."),
            ]),
    ]
}
