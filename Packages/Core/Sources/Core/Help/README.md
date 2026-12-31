# NorthTrace help

Plain-words help for people new to NorthTrace, written as each part of the app is built
(Joseph, 2026-11-23). Since Phase 10 (file 110) these files *are* the in-app help: Core
bundles this folder, `HelpLibrary` reads it, and Help ▸ NorthTrace Help shows one page per
file. They're the source of truth for what the app does.

**How to write here**

- Write for someone who has never used NorthTrace and finds technology intimidating: short
  sentences, everyday words, what to click and what happens.
- Describe what the app does now. When a port changes behaviour, change the draft in the same
  session. Don't describe Helix.
- Name menu items and buttons exactly as they appear, with their shortcut ("New Issue (⇧⌘I)").
- The Dev module is always optional: say so where it appears.
- Keep each file to one section of the app.
- Use only what the help screen shows: `#` for the page's title (once, first), `##` and `###`
  headings, paragraphs, `-` lists and `1.` lists (indent a list item's next lines by two
  spaces), and **bold**, `code` and links. Link to another page as `[Tasks](tasks.md)`.
- Every page needs a row in the table below; its order is the help's order, and its "Covers"
  text is the line shown under the page's name. Core's tests fail when a page and the table
  don't match.

**Sections**

| File | Covers |
|---|---|
| [getting-started.md](getting-started.md) | Your first few minutes: the sidebar, making a note and a task, and Undo |
| [welcome-tour.md](welcome-tour.md) | The Welcome tour on first launch, and Help ▸ Welcome to NorthTrace |
| [notes.md](notes.md) | Notes: writing, the two kinds, pictures, links, checklists, tags, sharing |
| [tasks.md](tasks.md) | Tasks: lists, due dates typed in words, the task screen, tasks found in a note |
| [reminders.md](reminders.md) | Sending tasks to Apple Reminders |
| [calendar.md](calendar.md) | Apple Calendar on the Mac: turning it on, and tasks in the NorthTrace calendar |
| [folders-projects.md](folders-projects.md) | Folders, projects and the project page |
| [capture.md](capture.md) | Capture: sorting what you captured into tasks, notes, plans and issues |
| [today.md](today.md) | The Today screen and Today's Note |
| [search-and-palette.md](search-and-palette.md) | Search and Go to Anything (⌘K); searching and reading everything on iPhone and iPad |
| [trash.md](trash.md) | The Trash |
| [dev.md](dev.md) | The Dev module (optional): issues, decisions, shipping a plan; Dev at a Glance on iPhone and iPad |
| [icloud-and-data.md](icloud-and-data.md) | iCloud sync (Settings ▸ iCloud & Data) |
| [constitutions.md](constitutions.md) | Constitutions (optional): the rules a coding agent follows, Default and Shared |
| [appearance.md](appearance.md) | Themes in Settings ▸ Appearance, and light or dark |
| [premium.md](premium.md) | Premium: the iPhone and iPad app, buying it once, Restore Purchases |
| [diagnostics.md](diagnostics.md) | Crash and performance reports kept on this Mac (Settings ▸ Diagnostics) |
| [siri-and-shortcuts.md](siri-and-shortcuts.md) | Siri and the Shortcuts app: Capture on iPhone and iPad; New Task, New Note, Today and projects on the Mac |
| [keyboard-shortcuts.md](keyboard-shortcuts.md) | Every keyboard shortcut, by what it's for |
| [grok-connector.md](grok-connector.md) | Using Grok with NorthTrace (optional): turning it on, setup, what it can do |
