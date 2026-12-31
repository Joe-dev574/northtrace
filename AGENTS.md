# AGENTS.md — NorthTrace

> Rules for AI coding agents (Grok) working in this repo.
> Repo: `~/north_trace` (Xcode project `north_trace.xcodeproj`). The app's name for people is **NorthTrace**.
> Last updated: 2026-12-29 (Phases 5–10d done; Phase 11 under way; the phone's Today works both ways).
> Mirrored in the NorthTrace note "AGENTS.md — NorthTrace" (`5BCBEFD0`). Change both together.

> This repository is the source of truth for the project. All coding agents should use this file.
> NorthTrace is licensed under the GNU General Public License v3.0; see [LICENSE](LICENSE).
> Contributors should read [CONTRIBUTING.md](CONTRIBUTING.md).

---

## What NorthTrace is

NorthTrace is Helix 2.0. It is **Joseph's manual, file-by-file migration of Helix 1** into a clean, multiplatform project. It is not a separate design. **Where this file, the plan, and Helix disagree, Helix wins**: update this file instead of following an old answer.

- **The Mac is where the work is done.** Notes, tasks, projects, the Dev module (build plans, issues, decisions, releases, Constitutions), and the Grok connector.
- **iPhone and iPad.** Search and read notes, projects, plans, Constitutions and docs. Today works both ways (Joseph, 2026-12-29, decision `FBDFAE12`, replacing `D11FA156`): tick a task, change its due date, or add one, and iCloud carries that to the Mac, and the Mac's changes back. The phone does not edit notes or organise the library, and it does not talk to Reminders or Calendar. Capture by kind (Idea, Issue, Inspiration, Note) waits in Capture until it's reviewed on the Mac. Calendar and Spotlight are in the first release (decision `82EE471E`, confirmed 2026-12-29).
- **Everything syncs** through SwiftData + the CloudKit private database in NorthTrace's own container.

Sources of truth, in order:

1. **The build plan "NorthTrace"** (`BD37E1FB`) **in NorthTrace itself**, read through the `northtrace` connector (since 2026-11-27, decision `FBB53142`; Helix's copy of the plan holds the per-file history from 2026-11-16 to 2026-11-27 and the Phase 5+ Gains Journal to row #483): its Context (work order and lessons), open questions, decisions and the "Audit:" issues.
2. **The Constitution "NorthTrace"**: `get_constitution(plan_id:)`.
3. **Helix 1 repo** at `~/Desktop/Helix-main`: `AGENTS.md` (the hard-won lessons, as background), `docs/plans/2026-11-08-northtrace-file-order.md` (the port order and a verdict for each file), `docs/plans/northtrace-suggestions.md`, `docs/plans/2026-11-12-helix-ios-and-sync.md`.
4. This file.

Work from the regular NorthTrace **tasks** (each title starts with its Phase). The Dev tasks inside the plan are a frozen earlier copy, so ignore them.

---

## How we work: one file at a time

Joseph ports each Helix 1 file himself, and the coding agent guides. For each file (or a tightly linked pair):

1. **Read** the Helix 1 file in full.
2. **Answer the four questions** before writing anything:
   - What is it *for*, in one sentence?
   - What does it depend on, and what depends on it?
   - What here is *history* (workarounds, legacy shims, code for removed features)?
   - What changes because of NorthTrace's rules?
3. **Write** the NorthTrace version. Keep what's right, drop the history, and split anything over about 400 lines.
4. **Test.** Ported tests come across with their file; pure logic gets Swift Testing tests. Build with zero warnings.
5. **Update the help** (`Packages/Core/Sources/Core/Help/`) for anything people will see differently.
6. **Log it in NorthTrace.** Tick the task and add a plan note (`add_plan_note`) saying what changed or was dropped, and why.

### Keep NorthTrace in step (every change)

Whenever a change alters the project's setup, rules, decisions or progress, update NorthTrace (through the `northtrace` connector) **in the same session**, before reporting the work as done:

- **A rule or the phase changed in this file** → replace the NorthTrace note "AGENTS.md — NorthTrace" (`5BCBEFD0`) with the same text (write Helix's picture marker in words there). Joseph has given standing permission for this one note. A change to the "Next" line alone waits for the next rule or phase change (Joseph, 2026-11-18).
- **A rule or convention changed** → update the Constitution (`46E496C4`).
- **A choice was made** → record a decision on the plan (`create_decision`); answered open questions get `- [x]` in the plan.
- **Work was done** → add a plan note (`add_plan_note`) and update or tick the matching task.
- **A finding was made** (a bug, risk, accessibility gap, dead code, duplication, setup/App Store gap or doc drift found in Helix 1 or the template) → append a block for the file to the NorthTrace note "NorthTrace — Migration Gains Journal (Phase 10+)" (`3C702273`) with `append_to_note`: a heading, numbered rows carrying on from the last number (the first is #484), and any "Fix in Helix 1 now" or "Lesson" lines. Refresh its tally at the end of each phase. Rows 1–161 (`E2AD150E`, in NorthTrace) and 162–483 (`8C6F3DB2`, in Helix) are closed. Joseph has given standing permission to replace this journal's text for the tally refresh (Joseph, 2026-11-18).
- Then say in the reply which NorthTrace items were updated.

Agents: don't port ahead of Joseph or write several files at once unless asked. Explain the Helix file; don't just paste a rewrite. Port comments as carefully as code, because stale Helix comments mislead.

---

## Status and work order

**Phase 0 (started 2026-11-14), before code:**

- 0.1 Read the lessons (Helix `AGENTS.md`, `docs/plans`, suggestions, Audit issues, Constitution).
- 0.2 Provisioning: own bundle ids, iCloud container, App Group, capabilities, App Store Connect record.
- 0.3 Create the project: multiplatform app + local packages, store-ready from day one.
- 0.4 Sync spike on two real devices in NorthTrace's container.
- 0.5 Editor spike: TextKit 2 on the Mac + a read-only renderer on the iPhone.
- **Checkpoint:** a signed, empty app that validates for the App Store on both platforms, with sync and the editor proven.

Then: 1 foundations (logging, colours, 8 themes, tokens) · 2 data model (schema rules + DuplicateRepair, soft delete, SyncResolver, Dev rules) · *(in Helix 1: `.helix` archive v2 with pictures)* · 3 importer · 4 app shell · 5 notes · 6 tasks, Reminders, Trash · 7 projects, Today, search, palette, Daily notes · 8 Dev screens · 9 connector · 10 settings, onboarding, docs, metrics · 10b phone capture + Siri · 10c phone search and reading · 10d Calendar and Spotlight (decision `82EE471E`) · 11 launch.

**Status (2026-11-27).** Short on purpose: the per-file detail (what each port changed or dropped) lives in the plan's notes (`BD37E1FB`, in NorthTrace), and the NorthTrace mirror of this file is updated when a rule or the phase changes, so its "Next" line may lag; the plan notes are current.

- Mac app target `north_trace` (`com.tnt.northTrace`, display name "NorthTrace") plus `north_traceTests` (`.Tests`) and `north_traceUITests` (`.UITests`). All are macOS-only, macOS 26.0 and Swift 6. The app and unit tests default to MainActor isolation.
- The UI-test target does **not** default to MainActor, because `XCTestCase` overrides (`setUpWithError`, the initialisers) are nonisolated. Mark UI-test methods `@MainActor` one by one.
- Types are PascalCase (`NorthTraceApp`, `NorthTraceTests`, `NorthTraceUITests`); the module stays `north_trace`. The Mac app's product is `NorthTrace.app` (`PRODUCT_NAME = NorthTrace`, `PRODUCT_MODULE_NAME = north_trace`, and the unit tests' `TEST_HOST` points at it), because the menu bar and About window show `CFBundleName`, which Xcode always fills from the product name; a Bundle name in the Info tab or `north-trace-Info.plist` doesn't stick (2026-11-28).
- iPhone/iPad target `north_trace_iOS` (`NorthTraceIOSApp`): same bundle id (Universal Purchase), display name "NorthTrace", iPhone + iPad, iOS 26.0, Swift 6, default MainActor. It has no test target; shared logic is tested in the packages.
- Layout (decision `AC409BC8`): target folders at the root, plus `Packages/` (Design, Core, Sync, Editor, Dev, Connector, each created when its phase starts) and `docs/plans/`.
- **Done:** Phase 1 foundations (`Packages/Design`: `AppLog`, colours, 8 themes, tokens, typography, components; 2026-11-14). Phase 2 data model (`Packages/Core`: every model, the Dev rules, `NorthTraceStore`, `DuplicateRepair`, `TrashPurge`, `SyncResolver`, `Capture`; 2026-11-16). Spikes 0.4 (sync, on the Mac and a real iPhone) and 0.5 (editor: `Packages/Editor`) passed Joseph's hand tests (2026-11-16). Phase 3 importer (`Core/Import`, `Editor/Mac/HelixRichText`; decision `C30ACB09`; 2026-11-17). Phase 4 app shell, files 37–53 (undo, typed navigation and router, launch work, the sidebar; 2026-11-18). Phase 5 notes, files 54–72 (`NoteBodyCodec` and stored `plainText`, the TextKit 2 Mac editor and the Markdown editor sharing one formatting toolbar, `NoteEditorSession`, pictures, links by id, checklists, tags, the inspector, the note list and window, Share; checkpoint: Joseph's picture round trip on the Mac and iPhone; 2026-11-22). Phase 6 tasks, Reminders and Trash, files 73–80 (`DueDateParser`, the task row, lists and screen, Reminders sync with one "NorthTrace" list and tasks you choose, decision `9B6D0BA6`, tasks found in a note, folders and projects going to the Trash with their contents, the Trash screen; checkpoint: Joseph's hand tests; 2026-11-22). Phase 7 projects, Today, search, palette and Daily notes, files 81–87b (`NewItemSheet` and New windows, the project page, the Today screen, Search, the ⌘K command palette, Today's Note found by `dailyKey`; checkpoint: Joseph's hand tests; 2026-11-23). Phase 8 the Dev screens, files 88–98 (issues, decisions, build plans with their phases, Next button, Ready to Ship? and Spec-Kit export, tech debt, releases with their checklist and App Review, the project page's Issues and Releases, Dev items to the Trash after a confirmation, Dev Home, the Dev help in `dev.md` (decision `59D3F1C9`), backlinks from Dev items; checkpoint: Joseph's hand tests; 2026-11-24). Phase 9 the Claude connector, files 99–104 (Mac only; `Packages/Connector`: the hardened HTTP/MCP rules, the token in the data-protection keychain under `com.tnt.northTrace.connector`, `ConnectorServer` on 127.0.0.1:47900 registered as "northtrace" (decision `7FD133CE`), with a 10-second idle timeout and 16 connections at most (the Mac app has `ENABLE_INCOMING_NETWORK_CONNECTIONS`), the read tools and the write tools by area, each write one "Claude: …" undo step through Core's own functions with the Trash refused, rich-text notes changed through Editor's `NoteBodyEdits`; NorthTrace ▸ Settings… (⌘,) with a Claude tab, `ClaudeConnectorPane`, setup for Claude Code and Xcode only; help in `claude-connector.md`, never `claude.md`, which a Mac reads as `CLAUDE.md`; checkpoint: Joseph's hand tests; 2026-11-24).
- **Now:** Phase 10, settings, onboarding, docs and metrics (files 105–111): the other Settings tabs join `SettingsView`'s TabView, then onboarding, the in-app help and the Welcome note, and metrics and diagnostics. File 105 (`ActionButton`, `ActionCard`) isn't ported: their only callers were Helix's Markdown link buttons (now the shared `NoteFormatToolbar`) and `IntegrationsView` (after the first release). Done: 106 (Settings ▸ Appearance: `AppearancePane` with Design's `ThemeCard` and `ThemePreview`, one split light/dark preview drawn from the palettes, no fixed font sizes; it replaces the debug `ThemeGallery`), 107 (Settings ▸ Constitutions: `ConstitutionsPane`, a list beside the editor through Core's Constitution functions, the Default renamable but never trashed, names unique, Move to Trash with plans falling back to the Default, `ConstitutionHelpSheet`; the Settings window now gets the store and undo history through `northTraceScene`; the Trash lists Constitutions) and 108 (`SettingsSheet` split by pane: Reminders (`RemindersPane`, the switch that was the debug File menu, with status, last sync and Sync Now) and iCloud & Data (`DataPane`: the iCloud switch worded from Core's tested `SyncDisplay`; no Helix import ships: Joseph has used NorthTrace daily since the Phase 3 import, and the debug import command is gone); Helix's Editor (Spotlight) and Calendar panes wait for after the first release, its Trash retention isn't a NorthTrace setting, its Support/About links were placeholders and the Mac's About window shows the version). Done: 108b (Settings ▸ Diagnostics: Core's `DiagnosticsLog` and `DiagnosticsRecorder`, MetricKit's reports kept on this Mac, at most 100, never sent anywhere; `MXMetricManager` until the minimum is 27, decision `37ED3B24`). Done: 109 (the Welcome to NorthTrace tour: `OnboardingView` in its own window, opened once per Mac by `OnboardingPresenter` and from Help ▸ Welcome to NorthTrace; words in `OnboardingPages`, rewritten for NorthTrace; UI tests pass `-hasSeenOnboarding YES`). Done: 110 (NorthTrace Help: the help pages moved from `docs/help/` into Core's `Help/` folder as package resources, decision `47683D09`; Core's `HelpLibrary` and `HelpDocument` read them, in the README table's order, with search; the Mac's `HelpWindow` under Help ▸ NorthTrace Help (⌘?), links between pages, and a fixed Help button on the Dev screens (`HelpButton`); new pages getting-started.md and keyboard-shortcuts.md). Done: 111 (the Welcome note: Core's `WelcomeNote`, a seed row with a fixed id whose text is the bundled `Seeds/Welcome.md`, added by `LaunchWork` on the Mac only, only to a library with no notes, once per Mac, and never rewritten; Helix's default folders and sample task dropped; Spotlight waits for after the first release). Phase 10 checkpoint passed (Joseph, 2026-11-28). Premium's code is in (task `7B598A21`, decision `CCC77475`): Core's `PremiumAccess` (the rule, product `com.tnt.northTrace.premium`) and `PremiumTransactions` (entitlements, and the listener that finishes every transaction); on iPhone and iPad `PremiumGate` shows the app or `GetPremiumView` (StoreKit's `StoreView` with its price and Restore Purchases); debug builds count as Premium unless `-NorthTracePremium NO`, Release builds always ask StoreKit. Still to do for Premium: the product in App Store Connect and a test purchase and restore (Joseph). **Now: Phase 10b** (files 112–114). Done: 112 (sorting captures on the Mac: `CaptureList` and `CaptureDetailScreen`, with Core's `Capture.SortAction`, the kind's suggestion first, and `sort(as:in:)` filing in a project; Helix's `CaptureFileStore` not ported, because pictures sync with the capture). Done: 113a (capture on iPhone and iPad: `PhoneRootView`'s Capture tab, `CaptureScreen` with kind, words, links, photos and camera, the waiting list, `CaptureEditScreen`; Core's `Capture+Editing`). A sorted capture's note is a Compose note whose text shows its pictures (Editor's `NoteBodyEdits.plain(_:pictures:)`, passed to Core's sorting as `Capture.RichBody`). Done: 114 (Siri and Shortcuts: on the Mac `NewTaskIntent` in the background, and `NewNoteIntent`, `ShowTodayIntent` and `OpenProjectIntent` (a `ProjectEntity`, by id) through `IntentHandoff` to the window's router; on iPhone and iPad `CaptureIntent` with `CaptureKindAppEnum`, in the background, checking Premium first; `supportedModes`, never `openAppWhenRun`). 113b, the share sheet and widget (new targets, so signing first), waits. **Now: Phase 10c** (new screens on iPhone and iPad, read-only per the Constitution, though the old plan said Today could tick and reschedule). Done: Today (`TodayPhoneScreen` with `TodaySnapshot.dueByToday` and `Note.daily(for:in:)`) and the readers (`NoteReaderScreen` with `NoteBodyView` or `MarkdownNoteView`, which uses Core's `HelpDocument`; `TaskReaderScreen`), and Search and reading everything (`SearchPhoneScreen`, a Search tab finding every kind through Core's `SearchRanking` (every word, any order) and the help through `HelpLibrary`, with Browse before typing; readers for projects, plans (stage, Next step, ship date, phases), issues, decisions, releases (App Review), Constitutions and help pages, linked through `ReaderLinks`; the Next-step and ship-date words moved from the Mac into Core's `PlanNextAction+Wording`), and Dev on the go (`DevGlanceScreen`, Dev at a Glance under Search's Browse: Needs Attention, active plans, releases under way and open issues from Core's `DevAttentionItem` and `DevHome`, worded by `DevHomeWording`, which moved from the Mac into Core; issues are logged from the phone as Issue captures). Done: the two-column layout (`ReadingSplitView`: Today and Search are each a `NavigationSplitView` that collapses to one stack in narrow windows; every reader link is a typed `ReadTarget` value; checked on the iPad Pro 13-inch and iPhone 17 simulators). Wrap-up: the debug spike screens are removed, no Mac-only wording is left for the phone, and getting-started.md has an iPhone and iPad section. Phase 10c checkpoint passed (Joseph, 2026-11-29). On 2026-12-29 Joseph reversed that read-only Today rule (decision `FBDFAE12`, replacing `D11FA156`): the phone ticks a task, changes its due date, or adds one, and iCloud carries that both ways. Notes, plans, issues, releases and organising stay read-only, and the phone does not talk to Reminders or Calendar. The phone's Today uses the same cards and Design tokens as the Mac. Phase 11 started and was saved (2026-11-29): journal rows #501–504 and #527 done, accessibility parts 1–2 done (contrast tested for all 8 themes), keyboard shortcuts parked (issue `CB2D0C18`); the rest waits (see the plan note "Phase 11 saved"). Phase 10d (decision `82EE471E`, replacing `138EBDF5`; Joseph wants the first release full featured) done, both parts passing Joseph's hand tests (2026-11-30): Calendar (task `03FBD14A`, Mac only: Core's `CalendarPlan` (tasks linked to events by the task's link in the event URL and the event's external identifier, never the local `ekEventID`) and `CalendarGrid`/`EventColumns`; `CalendarSync` sharing Reminders' EKEventStore, off until turned on in Settings ▸ Calendar, writing only its own "NorthTrace" calendar; Add to Calendar on the task screen; the Calendar section (month grid, day timeline with drag, `CalendarEventEditor`, `NewCalendarEventSheet` with an optional task); today's events on Today) and Spotlight (task `28B75306`: Core's `SpotlightPlan` and `SpotlightIndexer` on both apps, notes, tasks and projects, the Trash left out, note text opt-in on the Mac; a clicked result reaches the Mac's app delegate (`NorthTraceAppDelegate`) and goes through `IntentHandoff`; on the phone `PhoneRootView` opens it in Search through `PhoneHandoff`). Also in that stretch: the selection in the theme's tint (`themedSelection`, decision `332D771A`), text readable on selected rows (`ThemeTextStyle`), tag pages, double-click opens a note's window. The share sheet and widget (113b) and the Mac extras stay after the first release. **Now: Phase 11** again (see the plan note "Phase 11 saved"). **Next:** the App Store requirements (task `46BDD57A`): privacy manifests, Info.plist keys and usage strings, entitlements and build settings checked against what the app now does (Calendar, Spotlight, Premium); then Joseph's steps (App Store Connect record and Premium product, Archive → Validate on both platforms, schema promotion, the VoiceOver and theme hand checks). Tests: 519 Core, 20 Design, 137 Editor, 60 Connector.
- **Open checkpoints:** Phase 0 (task `D553EC40`): the App Store Connect record and Archive → Validate on both platforms.
- **Deferred on purpose:** Tasks are sent to Reminders from their own screen (file 77); a Reminders control in the note inspector, which Helix had, is left out until Joseph asks for it. The debug spike screens are gone: the Mac's Editor Spike at Phase 5's wrap-up, and `SyncSpikeView` (Core, both apps) with the iPhone's `DebugNotesView` at Phase 10c's wrap-up, replaced by the readers.
- iPhone → Mac sync can take 2–3 minutes after reconnecting (the phone's upload is a scheduled background task); that's normal.
- The iPhone app has `UIBackgroundModes = remote-notification` (in `north-trace-iOS-Info.plist` at the repo root, merged with the generated Info.plist; keep it out of the synced `north_trace_iOS` folder, which copies every file into the app). Without it the phone misses CloudKit's change pushes. Both apps have the push entitlement. The Mac app's own keys live the same way in `north-trace-Info.plist` (root): `UTExportedTypeDeclarations` declares `com.tnt.northTrace.item`, the drag type of `NavigationTarget`. Add Info.plist keys with Xcode's tool, never by hand.
- Both apps have a `PrivacyInfo.xcprivacy` (no tracking, no collected data; UserDefaults reason CA92.1) and `ITSAppUsesNonExemptEncryption = NO`. When code starts using another required-reason API (for example file timestamps or disk space), add it to **both** manifests.
- **Project file format:** `project.xcproj` is Xcode 27's JSON-style format, not `project.pbxproj`. Unknown keys are **silently ignored**, so a wrong key looks like it worked. Check every hand edit with `xcodebuild -list -project north_trace.xcodeproj -verbose`, which prints the exact JSON path of any error, and then with a real build. A local package is `"packages": [ { "kind": "local", "path": "Packages/<Name>" } ]` at the top level. Each app target links it with `"package-product-members": [ { "product-name": "<Name>", "build-phase": { "build-phase": "frameworks" } } ]`. Xcode rewrites these entries over several lines when it saves, so match the current layout before editing. Prefer Xcode's build-setting tool for settings; it can't remove SDK-scoped settings like `[sdk=iphoneos*]`.
- Running `swift test` from a sandboxed shell needs `CLANG_MODULE_CACHE_PATH` set to a writable folder (for example `$TMPDIR`). `.build/` is git-ignored (since `e855073`), so `--scratch-path` is optional.
- Still to do: the App Store Connect record (0.2) and Archive → Validate on both platforms.

---

## Identifiers (nothing shared with Helix 1)

| Thing | NorthTrace | Helix 1 (never touch) |
|---|---|---|
| Bundle id | `com.tnt.northTrace` (+ `.Share`, `.Widget`; tests `.Tests`, `.UITests`) | `com.tnt.Helix` |
| iCloud container | `iCloud.com.tnt.NorthTrace` | `iCloud.com.tnt.helix` |
| App Group | `group.com.tnt.NorthTrace` | `group.helix.tnt` |
| Connector Keychain service | `com.tnt.northTrace.connector` | `com.tnt.Helix.connector` |
| Connector port | its own port, **never 47821** | 47821 |
| Reminders | NorthTrace's own **"NorthTrace"** list only; sync stays **off** on each Mac until it's turned on (decision `9B6D0BA6`) | Helix's lists (Helix reads every list, so keep Helix's own sync off while trying NorthTrace's) |

The spellings are deliberate (Joseph, decision `4E3CBBF1`): the bundle id is `com.tnt.northTrace` (matching the App ID and its profiles), while the iCloud container and App Group use `NorthTrace`. Copy them exactly; don't "fix" the capitals.

Helix 1 stays the daily app until NorthTrace takes over. Both run on one Mac, so a shared container, Keychain item, port or Reminders list would corrupt data or duplicate reminders.

---

## Architecture

- **One multiplatform app** (macOS primary, iOS/iPadOS 26) plus **local Swift packages**: Core (models + pure rules), Sync, Editor, Dev, Connector, Design. Create each package when its phase starts. Shared code lives in a package; never keep a second copy for the phone.
- **Persistence:** one owner, `NorthTraceStore.open()`, creates the only `ModelContainer`; each app keeps it in a `static let` and hands it to every scene. Never create another container or context elsewhere. All models are listed in `CoreSchema.models` (= `NorthTraceSchemaV1`). The store lives at an explicit path in the App Group container (`Library/Application Support/NorthTrace/NorthTrace.store`, decision `FF543A9D`), never `groupContainer: .automatic`. A store that won't open shows `StoreUnavailableView`; there's no silent in-memory fallback.
- **Rules are pure value types** (stages, next step, ship readiness, release status, codecs, importer mapping, sync merge rules), tested without a database. Views only display and call them.
- **Writes** go through small domain functions that set both sides of every relationship and form one named undo step.
- **Navigation** uses typed state with a router type. NotificationCenter is only for cross-scene and system hand-offs. Never put ids in `userInfo`.
- **Save before keeping an item's ID.** A new item's `persistentModelID` is temporary until it's first saved (this caused Helix's Daily Log "randomly closes" bug). Build this into the navigation state.
- **Single instance:** at launch, refuse to open the store if another copy of NorthTrace (for example a second Xcode run) already has it open.
- **Free and Premium** (decision `B1FF71CD`): the Mac app is free. Premium is a StoreKit 2 in-app purchase that unlocks the iPhone/iPad app on every device (Universal Purchase). The phone app checks entitlements at launch and shows either the app or a "Get Premium" screen with Restore Purchases. `isPremium` is a pure, tested rule in Core; StoreKit calls live in one small service. Premium is a one-time $19.99 (US) non-consumable with no free trial (decision `A8390F18`); the free Mac app is the trial. Always show the price from StoreKit, never hard-coded. This is built in Phase 10.
- **Typography:** semantic text styles only: `Font.sectionHeader`, `.screenTitle`, `.subheading`, `.cardTitle` and the themed `.sectionHeaderStyle(theme)` / `.screenTitleStyle(theme)` / `.subheadingStyle(theme)` / `.sectionLabelStyle()` / `.fieldEyebrowStyle()`. Never `.font(.system(size:))` for text (Helix had 47). Never force or floor `.dynamicTypeSize(...)` at the scene root (Helix first fixed it at `.xLarge`, later floored it at `.xLarge...`; both overrode the person's own setting).

---

## The iCloud schema rules (Phase 2, never break them)

- No `@Attribute(.unique)`. Duplicates are merged by `DuplicateRepair` at launch. Its keeper must be the same on every device, so it sorts by newest `updatedAt`, then oldest `createdAt`, then id, never by fetch order; an exact tie is touched and merged on a later run, because two devices deleting opposite copies would lose the item (decision `7AE99646`). Moving an item to a new owner always takes it off the old owner's list (`addTask`, `attach`, `addChecklistItem` do), so deleting the old owner can't unlink it.
- Every stored property has a default; every relationship is optional and has an inverse; every to-many is `[X]? = []`.
- Read lists with `list ?? []`, remove with `list?.removeAll…`, and add with the `Optional.append` helper (`list.append(x)`, which creates a nil list). **Never `list?.append`**, which silently does nothing on nil.
- In `#Predicate` write `list?.contains { … } == true`. `#Predicate` can't compare Codable enum properties; filter in memory and comment why.
- **Stored raw values never change.** Every stored enum has a `displayName` and a test that locks its raw values. NorthTrace starts clean: raw values match the names (for example `shaping`, `building`), and the importer maps Helix's old values (`Draft`, `Active`, note types `Meeting`/`Update`/`Daily`, …) once. **No legacy decoding shims.**
- **Seed rows have fixed, well-known ids** (default folders, Welcome note, default Constitutions), so copies made on two devices merge. Find a seed row **by its id, never by its name**, so people can rename it (the Default Constitution is `Constitution.defaultID`, created by `Constitution.ensureDefault(in:)`). The same goes for items the app adds itself: a hardening checklist task carries its `HardeningCheck` key, so it's never found by title (Helix matched the English checklist text).
- **Name stored enum cases after what people see** (decision `FA49C76F`): for example `DecisionStatus.replaced`, not `superseded`. Helix's stored/shown mismatch broke its connector filters. Where people may type a status, accept either form (`DecisionStatus(matching:)`).
- **Enums that queries filter on are stored as their raw `String`** (for example `Note.typeRawValue`) with a computed property (`Note.type`) for code, because `#Predicate` can't compare Codable enums.
- **Upcoming** means the next 7 days (decision `8DD62E19`): `UserTask.isUpcoming(now:calendar:)` is the one rule for the badge, the Upcoming list and project counts.
- **Daily notes** are `.note` notes with `dailyKey` set to `yyyy-MM-dd` (`Note.dailyKey(for:)`). Never find a daily note by its title: Helix matched a formatted date string, which broke when the date format or language changed.
- **A note's words are stored with its body** (`Note.plainText`, decision `BDD0D9DA`): set only by `Note.edit(content:plainText:by:at:)` (rich text, from `NoteBodyCodec.stored(_:)`) or `edit(markdown:by:at:)` (Markdown is its own plain text). Search, previews and the connector read `plainText`; nothing outside Editor decodes a body.
- **Save open editors before reading a note from outside them** (Joseph, 2026-11-21): an editor saves typing after a 1.5-second pause, so the store can be behind the screen. Anything that reads a note's text from outside its editor (sharing, printing, export, the connector's reads, a future search index) first calls `NoteEditorSession.saveOpenEdits(of:)`, which saves every open editor of that note in any window. Writes from outside (the connector) still do the full open-editor handshake.
- **No data hidden in text.** Capture kind, photos, links and back-links are typed fields or relationships. Captures are their own `Capture` model with a `kind`, pictures and a sorted date.
- Don't name a model `Attachment` (it clashes with Swift Testing). Use `Picture` / `NoteAttachment`. Large pictures use external storage (synced as CloudKit assets) and are compressed.
- **Soft delete:** a delete sets a synced `deletedAt`; Undo clears it on any device; marked items are purged after 7 days. The 7 days are calendar days from the day an item was trashed (`TrashSchedule`), and the countdown on screen uses the same rule as `TrashPurge`; there's no retention setting. Queries exclude deleted items. There's no snapshot-and-rebuild undo.
- **Containers** (decision `9CE7EC8C`): Trash and Archive are separate. Trashing a container (a project, with its folders; a folder, with its subfolders, since Phase 6 file 79; a build plan, with its tasks, since Phase 8) moves its live items with it, all with the **same** `deletedAt`; Restore brings back only items whose `deletedAt` matches, so things deleted on their own stay in the Trash (`Project.moveToTrashWithContents` / `restoreFromTrash`). Relationships from a container to its items are `.nullify`; the purge removes trashed items one by one. A record's own parts (a release's checklist items and App Review submissions) cascade, because they have no life without it; its links to other records still unlink (decision `24406D5F`).
- **SyncResolver** owns link and conflict logic: links point to stable ids (`northtrace://note/<id>`), never titles; a typed `[[title]]` resolves to an id or says it's ambiguous; duplicate titles get an explicit, suggested repair; the last change wins. An open note whose text changed on another device shows the new version quietly when nothing typed here is unsaved, and otherwise shows the banner (Show the new version / Keep mine, which saves the other version as a copy) (decision `708A4429`). The same holds for one note open in two windows on this Mac: a `NoteEditorSession` treats an edit it didn't save as another editor's. Never find a note by its title, including seed notes like the Welcome note (Helix overwrote any note titled "Welcome to Helix").
- **Every model conforms to `SyncedRecord`** (`id`, `createdAt`, `updatedAt`, `deletedAt`) and is listed in `CoreSchema.models`. Domain functions call `touch()` on every edit. The Trash API is `isInTrash` / `moveToTrash(at:)` / `restore(at:)`. Never name anything `isDeleted`: SwiftData's `PersistentModel` already has it, meaning "deleted from the context".
- **Trees refuse loops twice** (folders, build plans): the model refuses a move that would put an item inside itself, and every walk up or down the tree (`isDescendant`, roll-ups) stops at an item it has already seen, because sync can still merge a loop made on two devices. Helix guarded plan loops only in one picker, so a sync loop made `rolledUpProgress` recurse forever.
- **Required fields are never pre-filled with prompts** (decision `62563E70`): templates and defaults give *hints* (placeholders) for required sections, never content, so a gate like "What, Why and Done when are filled in" keeps its meaning. Helix's templates wrote their prompts in as text, so a templated plan passed the gate untouched.
- **Models return facts, screens word them**: for example `BuildPlan.ShipTarget.overdue(days: 3)` or `buildDays`, never "Overdue by 3d" built in the model, so the wording is translatable and pluralised and the model takes dates as parameters.
- Models are ported leaves first. A relationship to a model that isn't ported yet is added when that model arrives, so the build stays green after every file.
- Develop against the CloudKit **development** schema. Promoting to production is a one-way step in Phase 11, after which models and fields can only be added.

---

## UI rules carried over from Helix

- **Theming:** every surface uses `.workspaceSurface(_:)` roles; colours come from `WorkspaceTheme` (8 themes, `Color(light:dark:)`). Every scene root applies `.workspaceThemed(theme)`, reading the choice with `@AppStorage(WorkspaceTheme.storageKey)` and `WorkspaceTheme(storedValue:)` (unknown values fall back to Xcode). No hard-coded colours and no `.preferredColorScheme`. Check new screens in several themes, light and dark.
- **Colours people pick** (tags, folders, projects) are stored as `#RRGGBB` strings. Validate input with `HexColor(_:)` (strict, returns `nil`), offer `UserColorPalette.colors`, and turn a picked `Color` back into a string with `hexString(in:)`. Never read `cgColor.components` (Helix crashed on grey colours that way). The caution/in-progress accent is `Color.attention`.
- **Tokens and components:** spacing from `Spacing` (xs 4, sm 8, md 16, lg 20, xl 24), corners from `Radius` (chip 10, card 12), cards with `.cardStyle(theme)`, state labels with `StatusBadge`, big editable titles with `TitleField` (keeps Helix's macOS height workaround for issue 833E6AF7).
- **Strings:** no central `L10n` enum. Text in SwiftUI views is extracted automatically into the target's `Localizable.xcstrings`; strings built in code use `String(localized:)`, with `bundle: .module` inside packages (each package sets `defaultLocalization: "en"` and has its own catalog). Counts use String Catalog plural variants, never "\(n) items" on its own (Helix showed "1 days"). Don't localize log messages.
- **Toolbars are fixed per screen.** Never let a segment, tab or state change add or remove toolbar items (it crashes AppKit with "Cannot unregister separator item"). State-dependent controls go in the content; transient filters go in a `safeAreaInset` chip.
- **Undo:** one router. The focused text editor's own history comes first, then the app-wide history. Toolbar, Edit menu and ⌘Z all use the router. Never observe `.NSUndoManagerCheckpoint` while reading `canUndo` (it loops).
- **Editors** must re-bind when the selected item changes. Helix editors captured their binding once and typed into the wrong note.
- Note editor: Apple Notes style, full width, with a slide-over `.inspector(isPresented:)`.
- Empty states use `ContentUnavailableView` with copy that teaches what to do next.
- **Every window shape:** size classes and adaptive layouts (foldable iPhone, all iPhones, iPad split view / Slide Over / Stage Manager, resizable Mac windows). Never use `UIScreen.main`, fixed sizes or orientation checks.
- **Docs:** every user-visible change updates the help in `Packages/Core/Sources/Core/Help/` in the same session (one Markdown file per section, plain words for newcomers, describing what the app does now; see its README for the rules and the table every page needs). Since Phase 10 (file 110) these files are the in-app help (Help ▸ NorthTrace Help), bundled with Core, so the iPhone's reader can show them too; Core's tests fail when a page and the README's table don't match (Joseph, 2026-11-23). The Dev module is always presented as optional.
- Dev shortcuts: ⌘⇧P plan · ⌘⇧D decision · ⌘⇧I issue · ⌘⇧R release · ⌃⌘P project.

### Pictures in notes

Pictures must survive **paste → save → close → reopen** on the Mac and display on every device. Run that round trip by hand after any codec or text-view change: in a note on the Mac, then on the iPhone (open the note from Search or Today in the reader, `NoteReaderScreen`).

- **Stored form** (decision `14D9C85B`, spike 0.5): a Compose note's body is a semantic Foundation `AttributedString` in a versioned JSON envelope, written and read only by `NoteBodyCodec` (`Packages/Editor`). It keeps meaning, never fonts: presentation intents (headings, code, quotes, lists, bold, italic, strikethrough), links, and NorthTrace's own `NoteTextScope` attributes (`picture`, `comment`, `highlight`, `underline`, and `checklist` for a list item's tick). Lists are list structure, never typed prefixes (decision `4954DC32`); tables live in Markdown notes as pipe tables, and Compose notes have none in the first release, because TextKit 2 can't draw `NSTextTable` (decision `AC022DC4`); underline is kept (`22764412`); there's no free text colour, and the colour button applies a palette highlight (`380BF30A`). Each platform turns it into fonts from the system text styles (`NoteBlockStyle`), so Dynamic Type applies. Text that isn't an envelope reads as plain text; a format change adds a version.
- **A picture is an attachment character (U+FFFC) carrying the `NoteAttachment`'s id.** The bytes live in the attachment row, never in the text, and never as text markers like Helix's `[helix-image:UUID]`. Editors reach pictures only through `NotePictureSource`, which the app supplies; Editor never depends on Core.
- The Mac editor (`NoteTextView`, TextKit 2) reads its text back to meaning after every edit (`NoteTextConverter`), so formatting from the Format menu or pasted from other apps is kept as bold/italic/code, and sizes and colours are dropped. A pasted picture is stored on the note and anchored at once; one that can't be stored is left out, never kept as a bare character.

---

## Swift 6 and concurrency

- Swift 6 language mode, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, complete checking, **zero warnings**, on every target including tests. (The exception is UI tests: XCTestCase overrides are nonisolated, so mark those methods `@MainActor` one by one.)
- `@Model` classes aren't main-actor isolated: in packages write `@Model public nonisolated final class …` (with the package's MainActor default, a plain class breaks the `PersistentModel` conformance), and the protocols they adopt are `nonisolated` too. Mark the pure value helpers they use `nonisolated`, and mark members that need main-actor state `@MainActor`. Extensions of a `@Model` class inherit `nonisolated`, but extensions of a struct or enum don't: write `nonisolated extension ShipReadiness { … }`, or its members fall back to the main actor.
- Anything created in an `App`'s `init` (or a `static let` it reads) runs before AppKit has started: `NSApp` is still nil there. Read it as `(NSApp as NSApplication?)`, and launch the app after shell changes, because package tests can't catch this.
- Use `isolated deinit` for main-actor teardown. Prefer real `Sendable` over an `UncheckedSendable` wrapper; when one is unavoidable, comment why.
- async/await only, never Combine.
- **Logging:** use `AppLog.<category>` from Design, never `print`. Add a category to `AppLog` (and its `categories` list) when its phase starts. Every target has `MEMBER_IMPORT_VISIBILITY` on, so a file that calls `.info`/`.error` on a logger must `import OSLog` itself; `import Design` alone isn't enough.
- Shared helpers that code off the main actor needs (like `AppLog`) are marked `nonisolated`, because packages default to the main actor.

---

## Grok connector (Phase 9, Mac only)

- A local MCP server on loopback only, with a bearer token in the Keychain. It's off until the user turns it on and uses its own port.
- The client is Grok (`grok mcp add --transport http --scope user`, user config only); the server, port, token, and tool names are unchanged.
- Tools run on the main actor against the app's one main context.
- Read tools answer in compact Markdown with ids. Write tools validate every argument first, then change inside one named undo group (`Grok: …`), set both sides of relationships, and never hard-delete.
- Note content writes do the open-editor handshake: `NoteEditorSession.saveOpenEdits(of:)` first, so the editor saves the person's typing, then `Note.edit(…)` stamped with this Mac's `DeviceIdentity`, so an open editor sees an edit it didn't save and reloads (no NotificationCenter). Rich-text bodies change only through Editor's `NoteBodyEdits`: adding text keeps every picture anchor and format, and replacing the whole text is refused while the note shows pictures, or has formatting unless the user agrees.
- Tool filters accept the names people see (for example "Replaced") as well as stored values.
- Hardening from the audit: constant-time token comparison and an idle timeout.
- No API-key AI in the app.

---

## Tests

- **Swift Testing** for unit tests, XCUIAutomation for UI tests.
- **Tests never open the real store.** Test pure logic in the packages with no app host; use an in-memory or temporary store for anything needing SwiftData. The app refuses to open its real store when XCTest is running, and the connector never starts in a test host. `NorthTraceStore.plan(for:)` gives the unit-test host an in-memory store, and UI tests launch the app with `-NorthTraceInMemoryStore` (debug builds).
- In tests, write `Core.Tag` where a type is expected (`FetchDescriptor<Core.Tag>`): Swift Testing has its own `Tag`.
- SwiftData tests keep the container in a variable (`let container = try CoreSchema.makeInMemoryContainer()`, then `container.mainContext`). Taking `.mainContext` straight off a temporary container lets the container be freed, and the next save crashes the test run (signal 5).
- Every pure rule and every stored enum's raw values have tests. The importer has a round-trip test against a real Helix 1 archive: `HelixRealArchiveTests` (Core) and `HelixRichTextTests` (Editor) read the newest `.helix` in `~/Desktop/Helix_Backups` (or `NORTHTRACE_HELIX_ARCHIVE`) and skip when there's none. The archive is personal data: never copy it into the repo.
- Run the full suite before calling anything done.

---

## App Store-ready at every checkpoint

- A `PrivacyInfo.xcprivacy` in every target that needs one.
- OS 26 deployment targets on every target, app and extensions.
- Each Info.plist key set in exactly one place; usage strings in plain words that match what the app really does; `ITSAppUsesNonExemptEncryption` set.
- The user-facing display name is `NorthTrace` (not the project name).
- Archive → Validate App passes on macOS and iOS.
- No "remove before submission" code. Debug-only behaviour lives behind `#if DEBUG` (Helix shipped a forced-onboarding TODO).

---

## Don't

- Touch Helix 1's data, container, App Group, Keychain item, port or Reminders lists. Importing from a `.helix` archive is read-only.
- Create a second `ModelContainer` / `ModelContext`.
- Hard-code colours or font sizes, or force a colour scheme or Dynamic Type size.
- Add toolbar items that change with state.
- Hide data in text, or add legacy decoding shims.
- Add third-party dependencies without discussing it first.
- Let a file grow past about 400 lines, or use spaces in file names. Folders mirror modules.
- Build post-first-release features (overview widgets, the share sheet, global hotkeys, the menu bar, quick entry) or the dropped ones (focus filters, Meeting/Update note types). EventKit **Reminders** sync (Phase 6) and **Calendar** (Phase 10d, Mac only), and **Spotlight** (Phase 10d) *are* in the first release (decision `82EE471E`, replacing `138EBDF5`).
- Change a plan's stage, mark a release released, record App Review results, replace a note's whole text (except the AGENTS note and the Gains Journal, see "Keep NorthTrace in step"), or move anything to the Trash in NorthTrace or Helix without asking Joseph.
