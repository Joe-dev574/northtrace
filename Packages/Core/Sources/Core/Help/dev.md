# The Dev module (optional)

The Dev module is for people who build software: it keeps track of build plans, issues,
decisions, tech debt and App Store releases alongside your notes and tasks. If you don't build
software, you can ignore it; nothing else depends on it.

## How the parts fit together

It's a small, opinionated toolkit for a durable record of what you built, why, and what you
chose, without ticket ceremony.

- **Build plan**: the living document for a feature or version. You write what, why and what
  "done" means before you build, then follow it through its stages. Once shipped it's the record
  of what you actually built. It isn't a ticket: writing it is the thinking.
- **Plan tasks**: the small steps inside one plan, with no due dates or priorities.
- **Phases**: a plan's blueprint, built one phase at a time, each with its own goal and checkpoint.
- **Decision**: a choice you'd forget in three months, with why and what else you considered.
  It's in effect until it's replaced or withdrawn; it never "completes".
- **Issue**: a bug or an observation, written down now and come back to later.
- **Tech debt**: not a separate kind of item, but a view of every issue and plan task you've
  flagged as tech debt.
- **Release**: one App Store version of a project. Plans are features; a release is what reaches
  the App Store.

### A typical flow

1. **Start a plan (⇧⌘P).** Fill in What, Why and Done when, then click **Next** beside the stage:
   it always shows the one thing to do now.
2. **Build it.** Break the work into tasks, or phases for a bigger plan. From the plan's page,
   **New Decision…** and **Log Issue…** make items already linked to it.
3. **Link what you learn.** When a decision fixes an issue, link them (**Resolves Issues** on the
   decision, or **Resolved by Decision** on the issue; it's the same link). Flag anything to
   revisit later as tech debt.
4. **Harden and ship.** **Move to Hardening** adds the checklist; **Ship It…** shows what's still
   open first. The shipped date and how long it took are recorded for you.
5. **Look back.** Write what you learned under **Learnings**; it shows on Dev Home's Recent
   Learnings card, so the record builds up over time.
6. **Release it.** Start a release (⇧⌘R), add the plans it ships, and follow it through App Review.

### How they connect

- A decision can come from a plan (**From Plan** on its page) and resolve issues.
- An issue can be found during a plan, resolved by a decision, and belong to a project and a
  release.
- A plan task belongs to one plan; **Make Full Task** links it to a task in your task lists.
- A plan can sit inside a larger plan (**Plan Tree**), whose progress counts its smaller plans.
- Plans, issues and releases can belong to a project; its page shows its issues and its
  releases as a timeline.

### Linking notes to plans

There are two ways, for different jobs:

- **Attach a note** from the plan's **Related Notes** section, for research, meeting notes and
  sketches you want kept with the plan. It shows on the plan and under the note's **Linked
  Plans**. The minus button unlinks it; it never deletes the note.
- **Type `[[`** in a plan section, decision or issue to link a note in passing, by choosing it
  from the list. The link points at the note itself, so renaming the note doesn't break it. The
  note's **Backlinks** (in its inspector) list the plans, issues and decisions that link to it.

Rule of thumb: attach what supports the plan; link what you mention in passing.

### Keyboard shortcuts

**⇧⌘P** New Build Plan · **⇧⌘D** New Decision · **⇧⌘I** New Issue · **⇧⌘R** New Release. Each
works while its list is open.

## Dev Home

**Dev Home** shows the path from idea to App Store at a glance.

- Along the top, how many plans are at each stage: Idea, Shaping, Building, Hardening, and
  Shipped in the last 30 days. Click a stage to see just those plans; **Show All** above the list
  brings back the rest.
- **Needs Attention** lists what's urgent: App Review rejections, critical and high-severity
  issues, plans and releases past their target date, and plans ready to ship.
- Cards show active plans, releases in progress (one per project) and recently released,
  recent learnings, open issues, decisions in effect, and tech debt with how old it is (new,
  aging, stale). Click a row to open it, or the arrow on a card to open the whole list.
- The search field looks through plans, issues, decisions and releases, including App Review
  notes, so a guideline number like "5.1.1" finds the release it was cited on.

## Issues

An issue is something that broke or needs fixing, with your notes on what you tried.

- **New Issue (⇧⌘I)** asks for what broke, how serious it is, and whether it's tech debt.
- The **Issues** list groups them: Open, Investigating, and (from the **Filter** menu) Resolved.
  The most serious come first. The Filter menu can also show only tech debt.
- An issue's page has its status, severity, how long it's been open, notes (where `[[` links to
  a note), what fixed it, and links to a project, the plan it was found during, and the decision
  that resolved it.
- Right-click an issue to resolve or reopen it, or move it to the Trash.

## Decisions

A decision records what you chose and why, so future you remembers.

- **New Decision (⇧⌘D)** asks for the decision and why.
- The **Decisions** list shows the ones in effect; the **Filter** menu also shows replaced and
  withdrawn ones (struck through).
- On a decision's page, its status menu has **In effect**, **Withdrawn**, and **Replaced by ▸**,
  where you pick the decision that took its place. Both are linked, and each one's History
  section opens the other.
- **Resolves Issues** links the issues this decision fixed.

## Tech debt

Tech debt is a shortcut you took that you'll pay for later. Flag an issue with **Tech Debt** on
its page, or a plan's task with **Tech Debt** in its right-click menu.

- The **Tech Debt** list shows both together, oldest first, with how many days old each one is.
  Click an issue to open it, or a task to open its plan.
- Right-click to resolve the issue or tick the task, to take the flag off (**Not Tech Debt**), or
  to move it to the Trash.
- The **Filter** menu's **Show Resolved and Done** also shows debt you've paid off.

## Build plans

A build plan is the living document for a feature or version: what you're building, why, and
what "done" means. Tasks, phases, decisions and issues hang off it.

- **New Plan (⇧⌘P)** asks for a name, a template (Blank, Feature, Bug Fix, Refactor or Spike)
  and, if you know them yet, what you're building and why. A template suggests questions for
  What and Why, and starts Open questions, Done when and Risks with a few lines you can edit.
- The **Build Plans** list groups plans by stage, closest to shipping first: Hardening,
  Building, Paused, Shaping, Idea, then Shipped. Each row shows how far along the plan is (the
  ring), its project, open tasks and issues, its target date and its next step. The **Filter**
  menu shows one project's plans; new plans go in that project.
- Right-click a plan to take its next step without opening it (when the step is a stage
  change), or to move it to the Trash.

- **Stages.** A plan moves Idea → Shaping → Building → Hardening → Shipped, and can be Paused.
  Click the stage badge under the title (or the toolbar's **Plan** menu) to change it. Start
  Building needs **What I'm building**, **Why** and **Done when** filled in; the page says
  **Missing:** with a link to each empty one.
- **Next.** The button beside the stage always says the one most useful next step: fill in a
  section, finish a phase, deal with a critical issue, finish the tasks, move to Hardening, or
  ship. Click it to do it, or to jump to the part of the page it names.
- **Sections.** Context, What, Why, Open questions, Done when and Risks are Markdown, and `[[`
  links to a note. Start an answered question's line with `- [x]` and it no longer counts as
  open. **Learnings** is for what you learn along the way (it becomes **Looking Back** once the
  plan is paused or shipped).
- **Phases.** Build a plan phase by phase, like a building from blueprints. Type a phase's name
  under **Phases** and press Return. Give it a goal and its own **Done when** lines; then
  **Start** it. A phase can only start when its goal and Done when are written and the phases
  before it are done. To **Finish** it, tick every Done-when line with `- [x]` and finish its
  tasks. A plan with phases moves to Hardening, and ships, only when every phase is done. The
  phase menu (…) moves a phase that hasn't started earlier or later, or removes it (its tasks
  stay in the plan).
- **Tasks.** Type a task and press Return; while a phase is being built, new tasks go in it.
  Right-click a task to put it in another phase, flag it as tech debt, or move it to the Trash.
  The arrow on a task makes a **full task** from it, which appears in Today and your task lists
  and can have a due date; ticking either one ticks both. To get a reminder, turn on **Send to
  Reminders** on the full task.
  Moving to Hardening adds a hardening checklist to the plan's tasks: tests, VoiceOver, Dynamic
  Type, contrast, themes, performance and no urgent issues.
- **Links.** Attach notes, record a **New Decision…** or **Log Issue…** already linked to the
  plan, put the plan in a project, and set a larger plan it's part of (**Plan Tree**); a larger
  plan shows how far along all its parts are. **Constitution** picks the rules a coding agent
  follows for this plan; the Default applies when none is picked.
- **Target and References.** Turn on a target ship date, and keep the plan's commit, pull
  request and ticket; web addresses get an Open button.
- **Export.** **Copy as Markdown** copies the whole plan. **Save as Spec-Kit Package…** saves a
  folder of Markdown files (plan, tasks, decisions, issues, learnings) that coding agents such as
  Grok read.
- **Move to Trash…** (in the Plan menu) takes the plan's tasks with it; restoring the plan from
  the Trash, or Undo, brings them back.

## Releases

A release is one App Store version of a project: 1.0, 1.0.1, 1.1. Plans are the features; a
release bundles the plans it ships and follows the version from preparing to released.

- **New Release (⇧⌘R)** asks for the project, the kind (First Release, Update or Hotfix), the
  version and the build. It suggests the next version number after the project's newest
  release, and adds the App Store checklist for that kind.
- The **Releases** list groups releases by project, newest version first, with each one's
  status, checklist progress, rejections and date.
- On a release's page:
  - **Stage** (the badge): Preparing, Beta or Ready to Submit, then **Mark Released**. While it's
    in App Review, the badge shows the latest review's answer.
  - **Build Plans in This Release**: add the plans this version ships. **Draft from Plans**
    writes a line in **What's New** for each one (it asks before replacing your text). What's
    New is the public text for the App Store, with a character count against Apple's limit;
    **Internal Notes** stay private.
  - **App Store Checklist**: tick items as you go, add your own, or right-click one to remove
    it. If the project was rejected before, the guidelines it was rejected under are listed at
    the top so you can double-check them.
  - **App Review**: **Record Submission** each time you send a build. Use the … menu to mark it
    Approved or Rejected, add Apple's message and the guidelines it cited, note your fix, and
    **Create Issue from Rejection** to track the fix like any bug. The whole history stays.
  - **Issues** lists the issues found in this version.
- The toolbar's **Release** menu copies the release notes as Markdown (with or without the
  internal notes), or moves the release to the Trash.

## Shipping a plan

Before a build plan is marked Shipped, **Ready to Ship?** lists what's still open: required
sections to fill in, unfinished phases, open issues, unfinished tasks, unanswered questions, and
the plan's "Done when" lines to tick off. A plan can't ship until its required sections are
filled in and every phase is done; anything else only warns, so you can **Ship Anyway**.

## Putting Dev items in the Trash

Changing a status never deletes anything: a shipped plan, a resolved issue or a replaced
decision keeps its history. When you want to get rid of a plan, issue, decision or release,
choose **Move to Trash…** (right-click it in its list, or use its page). NorthTrace asks first
and says what goes with it (a plan's tasks, a release's checklist and App Review records) and
what stays (linked issues, decisions, notes and plans). It waits in the Trash for 7 days; Undo
or **Restore** brings it back. A plan's single task goes to the Trash without asking; Undo
brings it back.

## On iPhone and iPad

On iPhone and iPad, open **Search** and tap **Dev at a Glance** (under Dev, before you type).
It's Dev Home in short: what needs attention (App Review rejections, urgent issues, overdue
plans and plans ready to ship), the plans being built with their **Next** step, the releases
under way with their App Review status, and open issues. Tap any of them to read it.

Everything here opens to read. To log an issue from your phone, use **Capture** and choose
**Issue**; you sort it into an issue on your Mac. Plans, decisions and releases change on the
Mac.
