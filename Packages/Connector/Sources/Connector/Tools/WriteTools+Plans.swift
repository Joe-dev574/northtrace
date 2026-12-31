//
//  WriteTools+Plans.swift
//  Connector
//
//  The write tools for build plans, their stages, phases and tasks (Phase 9, file 103), from Helix 1's HelixConnectorDevTools.swift. See WriteTools.swift for the rules.
//  Changes from Helix besides those:
//  - Stage changes go through the plan's own functions (`startBuilding`, `harden`, `ship`…);
//    the connector only words why a move is refused, from the plan's facts.
//  - A plan already Building (or further) can't have What, Why or Done when emptied, since
//    those are its gate (decision 62563E70); Helix let a rewrite blank them.
//  - New: phases (decision F46BF1A1), task details and phase moves, and a plan's parent.
//

import Core
import Foundation
import SwiftData

extension NorthTraceToolbox {

    private static let planSectionKeys: [(key: String, section: PlanSection)] = [
        ("context", .context), ("what", .what), ("why", .why),
        ("open_questions", .openQuestions), ("done_when", .doneWhen), ("risks", .risks),
    ]

    static var planWriteDefinitions: [[String: Any]] {
        let sections: [String: Any] = [
            "context": text("Context: stack, files, patterns to follow."),
            "what": text("What I'm building."), "why": text("Why."),
            "open_questions": text("Open questions, one per line; mark answered ones '- [x]'."),
            "done_when": text("Done when, one item per line."), "risks": text("Risks."),
        ]
        return [
            write("create_build_plan", "Create build plan",
                  "Creates a build plan in Shaping. Fill in What, Why and Done when so it can start Building.",
                  properties: sections.merging([
                    "title": text("Plan title."), "project_id": text("Project to file it under."),
                    "template": oneOf(BuildPlanTemplate.allCases.map(\.rawValue), "Starting template. Default blank."),
                  ]) { $1 }, required: ["title"]),
            write("update_build_plan", "Update build plan",
                  "Replaces the sections and fields you pass; the rest stay. Read the plan first with get_build_plan. Empty project_id, constitution_id or parent_id removes that link (no Constitution means the Default).",
                  properties: sections.merging([
                    "id": text("Build plan id."), "title": text("New title."),
                    "target_ship_date": text("YYYY-MM-DD, or empty to clear."),
                    "commit_hash": text("Commit hash."), "pr_url": text("Pull request URL."), "ticket_url": text("Outside ticket URL."),
                    "project_id": text("Project id."), "constitution_id": text("Constitution this plan follows."),
                    "parent_id": text("Larger plan this one is part of."),
                  ]) { $1 }, required: ["id"]),
            write("add_plan_note", "Add plan note",
                  "Adds a dated entry to a build plan's Learnings: progress, discoveries, gotchas.",
                  properties: ["plan_id": text("Build plan id."), "text": text("The note.")], required: ["plan_id", "text"]),
            write("set_plan_stage", "Change plan stage",
                  "Moves a plan using NorthTrace's rules: Building needs What, Why and Done when; Hardening needs every phase done and adds the hardening checklist; Shipped needs Building or Hardening. 'reopen' brings a shipped plan back to Building. Ask the user first.",
                  properties: ["id": text("Build plan id."),
                               "stage": oneOf(["shaping", "building", "hardening", "paused", "shipped", "reopen"], "The new stage.")],
                  required: ["id", "stage"]),
            write("add_plan_phase", "Add phase", "Adds a phase after a plan's others. A phase needs a Goal and Done when before it can start.",
                  properties: ["plan_id": text("Build plan id."), "title": text("Phase title."),
                               "goal": text("What this phase delivers."), "done_when": text("Done when, one item per line.")],
                  required: ["plan_id", "title"]),
            write("update_plan_phase", "Update phase", "Changes a phase's title, Goal or Done when. Tick a Done-when item by writing it as '- [x] …'.",
                  properties: ["id": text("Phase id (from get_build_plan)."), "title": text("New title."),
                               "goal": text("Goal."), "done_when": text("Done when.")], required: ["id"]),
            write("set_phase_status", "Start or finish phase",
                  "start: begins the next phase (its Goal and Done when written, earlier phases done). finish: needs every Done-when item ticked and every task in it done. reopen: puts a done phase back to current.",
                  properties: ["id": text("Phase id."), "action": oneOf(["start", "finish", "reopen"], "What to do.")],
                  required: ["id", "action"]),
            write("add_plan_task", "Add plan task", "Adds a task to a build plan, optionally in one of its phases.",
                  properties: ["plan_id": text("Build plan id."), "title": text("Task title."), "details": text("Details."),
                               "tech_debt": flag("Flag as tech debt."), "phase_id": text("Phase to put it in.")],
                  required: ["plan_id", "title"]),
            write("update_plan_task", "Update plan task", "Changes a plan task's title, details, tech-debt flag or phase (empty phase_id takes it out of its phase).",
                  properties: ["id": text("Plan task id."), "title": text("New title."), "details": text("Details."),
                               "tech_debt": flag("Tech debt."), "phase_id": text("Phase id, or empty.")], required: ["id"]),
            write("set_plan_task_done", "Tick plan task", "Marks a plan task done (or not done).",
                  properties: ["id": text("Plan task id (from get_build_plan)."), "done": flag("Default true.")], required: ["id"]),
        ]
    }

    func callPlanWrite(_ name: String, _ args: ConnectorArguments) throws -> String? {
        switch name {
        case "create_build_plan": try createPlan(args)
        case "update_build_plan": try updatePlan(args)
        case "add_plan_note": try addPlanNote(args)
        case "set_plan_stage": try setStage(args)
        case "add_plan_phase": try addPhase(args)
        case "update_plan_phase": try updatePhase(args)
        case "set_phase_status": try setPhaseStatus(args)
        case "add_plan_task": try addPlanTask(args)
        case "update_plan_task": try updatePlanTask(args)
        case "set_plan_task_done": try setPlanTaskDone(args)
        default: nil
        }
    }

    // MARK: - Plans

    private func createPlan(_ args: ConnectorArguments) throws -> String {
        let title = try args.requiredString("title")
        let project = try writable(Project.self, "project_id", args, label: "project")
        let template = try args.choice("template", BuildPlanTemplate.self, displayName: \.displayName) ?? .blank
        return try change("Create Plan") {
            // A non-blank title always makes a plan.
            guard let plan = BuildPlan.makeNew(titled: title, template: template, project: project, context: context) else { return "" }
            for (key, section) in Self.planSectionKeys {
                if let value = args.text(key), !value.isEmpty { plan.setText(value, of: section, at: now()) }
            }
            let next = plan.isMinimallyComplete
                ? "Ready to start Building."
                : "To start Building, fill in " + plan.missingRequiredSections.map(\.displayName).joined(separator: ", ") + "."
            return "Created build plan “\(ConnectorFormat.title(title))” (id: \(plan.id)), \(plan.status.displayName). \(next)"
        }
    }

    private func updatePlan(_ args: ConnectorArguments) throws -> String {
        let plan = try writable(BuildPlan.self, id: args.requiredUUID("id"), label: "build plan")
        let title = args.text("title")
        if title?.isEmpty == true { throw ConnectorToolError.failed("title can't be empty.") }
        let sections = Self.planSectionKeys.compactMap { key, section in args.text(key).map { (section, $0) } }
        if [.building, .hardening, .shipped].contains(plan.status) {
            let blanked = sections.filter { $0.0.isRequired && $0.1.isEmpty }.map(\.0.displayName)
            if !blanked.isEmpty {
                throw ConnectorToolError.failed("“\(plan.title)” is \(plan.status.displayName), so \(blanked.joined(separator: ", ")) can't be emptied.")
            }
        }
        let target = try args.optionalDate("target_ship_date")
        let project = try clearable(Project.self, "project_id", args, label: "project")
        let constitution = try clearable(Constitution.self, "constitution_id", args, label: "Constitution")
        let parent = try clearable(BuildPlan.self, "parent_id", args, label: "build plan")
        if case .some(.some(let newParent)) = parent, newParent === plan || newParent.isDescendant(of: plan) {
            throw ConnectorToolError.failed("A plan can't be part of itself or of a plan inside it.")
        }
        let references: [(String, BuildPlan.Reference, String)] = [
            ("commit_hash", .commit, "commit"), ("pr_url", .pullRequest, "PR"), ("ticket_url", .ticket, "ticket"),
        ]
        return try change("Edit Plan") {
            let date = now()
            var changed: [String] = []
            if let title { plan.rename(to: title, at: date); changed.append("title") }
            for (section, value) in sections { plan.setText(value, of: section, at: date); changed.append(section.displayName) }
            if let target { plan.setTargetShipDate(target, at: date); changed.append("target ship date") }
            for (key, kind, label) in references {
                if let value = args.text(key) { plan.setReference(kind, to: value, at: date); changed.append(label) }
            }
            if let project { plan.assign(to: project); changed.append("project") }
            if let constitution { plan.follow(constitution); changed.append("Constitution") }
            if let parent { plan.setParent(parent); changed.append("larger plan") }
            return Self.updated(changed, on: plan.title)
        }
    }

    private func addPlanNote(_ args: ConnectorArguments) throws -> String {
        let plan = try writable(BuildPlan.self, id: args.requiredUUID("plan_id"), label: "build plan")
        let note = try args.requiredString("text")
        return try change("Add Plan Note") {
            let date = now()
            let entry = "- \(ConnectorFormat.day(date)): \(note)"
            let existing = plan.learnings.trimmingCharacters(in: .whitespacesAndNewlines)
            plan.setLearnings(existing.isEmpty ? entry : existing + "\n" + entry, at: date)
            return "Added to Learnings on “\(ConnectorFormat.title(plan.title))”."
        }
    }

    private func setStage(_ args: ConnectorArguments) throws -> String {
        let plan = try writable(BuildPlan.self, id: args.requiredUUID("id"), label: "build plan")
        let stage = try args.requiredString("stage").lowercased()
        let from = plan.status
        func refuse(_ reason: String) -> ConnectorToolError {
            .failed("Can't move “\(plan.title)” (\(from.displayName)): \(reason)")
        }
        let missing = plan.missingRequiredSections.map(\.displayName).joined(separator: ", ")
        let unfinished = plan.sortedPhases.filter { $0.status != .done }.map(\.title).joined(separator: ", ")
        switch stage {
        case "shaping":
            guard from == .idea else { throw refuse("only an Idea can move to Shaping.") }
        case "building":
            guard [.idea, .shaping, .paused].contains(from) else {
                throw refuse(from == .shipped ? "use stage 'reopen' for a shipped plan." : "it's already under way.")
            }
            guard plan.isMinimallyComplete else { throw refuse("fill in \(missing) first (update_build_plan).") }
        case "hardening":
            guard from == .building else { throw refuse("only a plan in Building can move to Hardening.") }
            guard plan.phasesComplete else { throw refuse("finish every phase first: \(unfinished).") }
        case "paused":
            guard from.isInProgress else { throw refuse("only a plan in Building or Hardening can be paused.") }
        case "shipped":
            guard from.isInProgress else { throw refuse("only a plan in Building or Hardening can ship.") }
            guard plan.isMinimallyComplete else { throw refuse("fill in \(missing) first.") }
            guard plan.phasesComplete else { throw refuse("finish every phase first: \(unfinished).") }
        case "reopen":
            guard from == .shipped else { throw refuse("only a shipped plan can be reopened.") }
        default:
            throw ConnectorToolError.failed("stage must be shaping, building, hardening, paused, shipped or reopen.")
        }
        // Like the "Ready to ship?" check, open items warn but don't block.
        let readiness = stage == "shipped" ? ShipReadiness(plan: plan) : nil
        return try change("Change Stage") {
            let date = now()
            switch stage {
            case "shaping": plan.startShaping(at: date)
            case "building": plan.startBuilding(at: date)
            case "hardening": plan.harden(at: date)
            case "paused": plan.pause(at: date)
            case "shipped": plan.ship(at: date)
            default: plan.reopen(at: date)
            }
            var message = "“\(ConnectorFormat.title(plan.title))”: \(from.displayName) → \(plan.status.displayName)."
            if stage == "hardening" { message += " Added the hardening checklist as plan tasks." }
            if let readiness, !readiness.isClear {
                let open = [ConnectorFormat.plural(readiness.openTasks.count, "open task"),
                            ConnectorFormat.plural(readiness.openIssues.count, "open issue"),
                            ConnectorFormat.plural(readiness.openQuestions.count, "open question")]
                message += " Shipped with " + open.joined(separator: ", ") + "."
            }
            return message
        }
    }

    // MARK: - Phases

    private func addPhase(_ args: ConnectorArguments) throws -> String {
        let plan = try writable(BuildPlan.self, id: args.requiredUUID("plan_id"), label: "build plan")
        let title = try args.requiredString("title")
        return try change("Add Phase") {
            guard let phase = plan.makePhase(titled: title, context: context) else { return "" }
            if let goal = args.text("goal") { phase.setGoal(goal, at: now()) }
            if let doneWhen = args.text("done_when") { phase.setDoneWhen(doneWhen, at: now()) }
            let spec = phase.hasSpec ? "" : " Write its Goal and Done when before it starts."
            return "Added phase \(phase.number ?? 0) “\(ConnectorFormat.title(title))” (id: \(phase.id)) to “\(plan.title)”.\(spec)"
        }
    }

    private func livePhase(_ args: ConnectorArguments) throws -> (PlanPhase, BuildPlan) {
        let phase = try writable(PlanPhase.self, id: args.requiredUUID("id"), label: "phase")
        guard let plan = phase.plan, !plan.isInTrash else { throw ConnectorToolError.failed("That phase's plan is in the Trash.") }
        return (phase, plan)
    }

    private func updatePhase(_ args: ConnectorArguments) throws -> String {
        let (phase, _) = try livePhase(args)
        let title = args.text("title")
        if title?.isEmpty == true { throw ConnectorToolError.failed("title can't be empty.") }
        return try change("Edit Phase") {
            var changed: [String] = []
            if let title { phase.rename(to: title, at: now()); changed.append("title") }
            if let goal = args.text("goal") { phase.setGoal(goal, at: now()); changed.append("Goal") }
            if let doneWhen = args.text("done_when") { phase.setDoneWhen(doneWhen, at: now()); changed.append("Done when") }
            return Self.updated(changed, on: phase.title)
        }
    }

    private func setPhaseStatus(_ args: ConnectorArguments) throws -> String {
        let (phase, plan) = try livePhase(args)
        let action = try args.requiredString("action").lowercased()
        func refuse(_ reason: String) -> ConnectorToolError { .failed("Can't \(action) “\(phase.title)”: \(reason)") }
        switch action {
        case "start":
            switch plan.startBlock(for: phase) {
            case .missingSpec?: throw refuse("write its Goal and Done when first (update_plan_phase).")
            case .anotherPhaseIsCurrent?: throw refuse("finish “\(plan.currentPhase?.title ?? "")” first.")
            case .earlierPhaseNotDone?: throw refuse("an earlier phase isn't done.")
            case .notUpcoming?: throw refuse("it has already started.")
            case nil: break
            }
        case "finish":
            guard phase.status == .current else { throw refuse("it isn't the current phase.") }
            let checkpoint = phase.checkpoint
            guard checkpoint.isClear else {
                var left: [String] = []
                if !checkpoint.hasSpec { left.append("its Goal and Done when") }
                if checkpoint.openCriteria > 0 { left.append(ConnectorFormat.plural(checkpoint.openCriteria, "Done-when item") + " to tick") }
                if checkpoint.openTasks > 0 { left.append(ConnectorFormat.plural(checkpoint.openTasks, "open task")) }
                throw refuse("still to do: " + left.joined(separator: ", ") + ".")
            }
        case "reopen":
            guard phase.status == .done else { throw refuse("it isn't done.") }
            guard plan.currentPhase == nil else { throw refuse("“\(plan.currentPhase?.title ?? "")” is current; finish it first.") }
        default:
            throw ConnectorToolError.failed("action must be start, finish or reopen.")
        }
        return try change(action == "start" ? "Start Phase" : action == "finish" ? "Finish Phase" : "Reopen Phase") {
            switch action {
            case "start": plan.startPhase(phase, at: now())
            case "finish": plan.completePhase(phase, at: now())
            default: plan.reopenPhase(phase, at: now())
            }
            return "Phase “\(ConnectorFormat.title(phase.title))” is now \(phase.status.displayName)."
        }
    }

    // MARK: - Plan tasks

    private func addPlanTask(_ args: ConnectorArguments) throws -> String {
        let plan = try writable(BuildPlan.self, id: args.requiredUUID("plan_id"), label: "build plan")
        let title = try args.requiredString("title")
        let phase = try writable(PlanPhase.self, "phase_id", args, label: "phase")
        if let phase, phase.plan !== plan { throw ConnectorToolError.failed("That phase belongs to another plan.") }
        return try change("Add Plan Task") {
            guard let task = plan.makeTask(titled: title, in: phase, context: context) else { return "" }
            if let details = args.text("details") { task.setDetails(details, at: now()) }
            if args.bool("tech_debt") { task.setTechDebt(true, at: now()) }
            let place = phase.map { " (phase “\($0.title)”)" } ?? ""
            return "Added plan task “\(ConnectorFormat.title(title))” (id: \(task.id)) to “\(plan.title)”\(place)."
        }
    }

    private func livePlanTask(_ args: ConnectorArguments) throws -> DevTask {
        let task = try writable(DevTask.self, id: args.requiredUUID("id"), label: "plan task")
        if task.buildPlan?.isInTrash == true { throw ConnectorToolError.failed("That task's plan is in the Trash.") }
        return task
    }

    private func updatePlanTask(_ args: ConnectorArguments) throws -> String {
        let task = try livePlanTask(args)
        let title = args.text("title")
        if title?.isEmpty == true { throw ConnectorToolError.failed("title can't be empty.") }
        let phase = try clearable(PlanPhase.self, "phase_id", args, label: "phase")
        if case .some(.some(let newPhase)) = phase, newPhase.plan !== task.buildPlan {
            throw ConnectorToolError.failed("That phase belongs to another plan.")
        }
        return try change("Edit Plan Task") {
            var changed: [String] = []
            if let title { task.rename(to: title, at: now()); changed.append("title") }
            if let details = args.text("details") { task.setDetails(details, at: now()); changed.append("details") }
            if let debt = args.optionalBool("tech_debt") { task.setTechDebt(debt, at: now()); changed.append("tech debt") }
            if let phase {
                if let phase { phase.addTask(task) } else { task.phase?.removeTask(task) }
                changed.append("phase")
            }
            return Self.updated(changed, on: task.title)
        }
    }

    private func setPlanTaskDone(_ args: ConnectorArguments) throws -> String {
        let task = try livePlanTask(args)
        let done = args.optionalBool("done") ?? true
        return try change(done ? "Complete Plan Task" : "Reopen Plan Task") {
            // Also ticks or unticks a task promoted from it, as the plan screen does.
            if task.isCompleted != done { task.toggleCompletion(at: now()) }
            return "“\(ConnectorFormat.title(task.title))” is now \(done ? "done" : "not done")."
        }
    }
}
