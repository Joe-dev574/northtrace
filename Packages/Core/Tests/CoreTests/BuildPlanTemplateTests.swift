import Testing
@testable import Core

struct BuildPlanTemplateTests {

    @Test func storedValuesNeverChange() {
        #expect(BuildPlanTemplate.allCases.map(\.rawValue) == ["blank", "feature", "bugfix", "refactor", "spike"])
    }

    /// Helix wrote the What/Why prompts in as content, so a templated plan passed the gate.
    @Test(arguments: BuildPlanTemplate.allCases)
    func aTemplatedPlanStillHasToBeWrittenUp(_ template: BuildPlanTemplate) {
        let plan = BuildPlan(title: "New thing")
        plan.apply(template)
        #expect(plan.what.isEmpty && plan.why.isEmpty)
        #expect(!plan.isMinimallyComplete)
        #expect(!plan.startBuilding())
    }

    @Test func whatAndWhyGetHintsInstead() {
        let plan = BuildPlan(title: "x")
        plan.apply(.bugfix)
        #expect(plan.template == .bugfix)
        #expect(plan.placeholder(for: .what) != PlanSection.what.placeholder)
        #expect(plan.placeholder(for: .context) == PlanSection.context.placeholder)
        #expect(!plan.doneWhen.isEmpty && !plan.openQuestions.isEmpty && !plan.risks.isEmpty)
    }

    /// Helix kept the first template's text when switching, because only empty sections filled.
    @Test func switchingReplacesUneditedStarterText() {
        let plan = BuildPlan(title: "x")
        plan.apply(.feature)
        plan.apply(.bugfix, replacing: .feature)
        #expect(plan.doneWhen == BuildPlanTemplate.bugfix.starterText(for: .doneWhen))
        #expect(plan.risks == BuildPlanTemplate.bugfix.starterText(for: .risks))
    }

    @Test func switchingKeepsWhatThePersonTyped() {
        let plan = BuildPlan(title: "x")
        plan.apply(.feature)
        plan.doneWhen = "- My own definition"
        plan.apply(.spike, replacing: .feature)
        #expect(plan.doneWhen == "- My own definition")
        #expect(plan.openQuestions == BuildPlanTemplate.spike.starterText(for: .openQuestions))
    }

    @Test func blankClearsUneditedStarterText() {
        let plan = BuildPlan(title: "x")
        plan.apply(.refactor)
        plan.apply(.blank, replacing: .refactor)
        #expect(plan.doneWhen.isEmpty && plan.risks.isEmpty && plan.openQuestions.isEmpty)
        #expect(plan.template == .blank)
    }
}
