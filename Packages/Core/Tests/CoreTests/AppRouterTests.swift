import Foundation
import Testing
@testable import Core

struct AppRouterTests {

    @Test func aWindowStartsAtToday() {
        let router = AppRouter()
        #expect(router.section == .today)
        #expect(router.detail == nil)
        #expect(!router.canGoBack)
    }

    /// One call sets both: no reset-then-set race between section and item.
    @Test func openingAnItemSetsItsSectionAndTheItemTogether() {
        let router = AppRouter()
        let note = NavigationTarget.note(UUID())
        router.open(note)
        #expect(router.section == .notes)
        #expect(router.detail == note)

        let project = UUID()
        router.open(.task(UUID()), in: .project(project))
        #expect(router.section == .project(project))
    }

    @Test func everyKindHasAHomeSection() {
        let id = UUID()
        #expect(SidebarSection.home(of: .task(id)) == .allTasks)
        #expect(SidebarSection.home(of: .capture(id)) == .capture)
        #expect(SidebarSection.home(of: .project(id)) == .project(id))
        #expect(SidebarSection.home(of: .folder(id)) == .folder(id))
        #expect(SidebarSection.home(of: .plan(id)) == .plans)
        #expect(SidebarSection.home(of: .issue(id)) == .issues)
        #expect(SidebarSection.home(of: .decision(id)) == .decisions)
        #expect(SidebarSection.home(of: .release(id)) == .releases)
    }

    @Test func backReturnsToTheExactPlace() {
        let router = AppRouter()
        let note = NavigationTarget.note(UUID())
        router.open(note)
        router.select(.trash)
        router.goBack()
        #expect(router.section == .notes)
        #expect(router.detail == note)
        router.goBack()
        #expect(router.section == .today)
        #expect(!router.canGoBack)
    }

    @Test func returningToASectionShowsItsLastItem() {
        let router = AppRouter()
        let first = NavigationTarget.note(UUID()), second = NavigationTarget.note(UUID())
        router.select(.notes)
        router.show(first)
        router.show(second)
        router.select(.trash)
        #expect(router.detail == nil)
        router.select(.notes)
        #expect(router.detail == second)
    }

    @Test func backStopsAtItsLimit() {
        let router = AppRouter()
        for _ in 0..<30 { router.open(.note(UUID())) }
        #expect(router.history.count == AppRouter.historyLimit)
    }

    @Test func aGoneItemIsForgottenEverywhere() {
        let router = AppRouter()
        let gone = NavigationTarget.note(UUID())
        router.open(gone)
        router.select(.trash)
        router.forget(gone)
        router.goBack()
        #expect(router.section == .notes)
        #expect(router.detail == nil)
        router.select(.trash)
        router.select(.notes)
        #expect(router.detail == nil)
    }

    @Test func aWindowRestoresItsPlace() throws {
        let router = AppRouter()
        let folder = UUID(), note = NavigationTarget.note(UUID())
        router.open(note, in: .folder(folder))
        let saved = try #require(router.saved)

        let restored = AppRouter()
        restored.restore(from: saved)
        #expect(restored.section == .folder(folder))   // Helix couldn't restore folders, projects or tags
        #expect(restored.detail == note)
        #expect(!restored.canGoBack)

        restored.restore(from: Data("junk".utf8))
        #expect(restored.section == .folder(folder))
    }
}

struct NavigationLookupTests {

    @Test func targetsFindTheirItemsByID() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let note = Note(title: "Plan")
        let plan = BuildPlan(title: "Ship")
        context.insert(note)
        context.insert(plan)
        // No save needed: the id is the item's own, not SwiftData's temporary one.
        #expect(NavigationTarget.note(note.id).record(in: context) === note)
        #expect(NavigationTarget.plan(plan.id).record(in: context) === plan)
        #expect(NavigationTarget.note(plan.id).record(in: context) == nil)   // the right kind only
        #expect(NavigationTarget.issue(UUID()).record(in: context) == nil)
    }

    @Test func fixedSectionsHaveNames() {
        let fixed: [SidebarSection] = [.today, .allTasks, .upcoming, .overdue, .flagged, .capture, .notes, .search,
                                       .trash, .devHome, .plans, .issues, .decisions, .techDebt, .releases]
        #expect(fixed.allSatisfy { $0.displayName?.isEmpty == false })
        #expect(SidebarSection.project(UUID()).displayName == nil)
    }
}
