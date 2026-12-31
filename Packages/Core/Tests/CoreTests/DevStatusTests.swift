import Testing
@testable import Core

struct IssueSeverityTests {

    /// Stored numbers match Helix 1's; never renumber.
    @Test func storedValuesNeverChange() {
        #expect(IssueSeverity.allCases.map(\.rawValue) == [1, 2, 3, 4])
    }

    /// The raw value already sorts most-severe first; no letter matching needed.
    @Test func sortsMostSevereFirst() {
        #expect([IssueSeverity.low, .critical, .medium, .high].sorted() == [.critical, .high, .medium, .low])
    }

    @Test func defaultIsMedium() {
        #expect(IssueSeverity.defaultSeverity == .medium)
    }

    @Test func lettersAndNamesAreUnique() {
        #expect(Set(IssueSeverity.allCases.map(\.letter)).count == 4)
        #expect(Set(IssueSeverity.allCases.map(\.displayName)).count == 4)
    }
}

struct IssueStatusTests {

    @Test func storedValuesNeverChange() {
        #expect(IssueStatus.allCases.map(\.rawValue) == ["open", "investigating", "resolved"])
    }

    @Test func onlyResolvedIsDone() {
        #expect(IssueStatus.open.isOpen && IssueStatus.investigating.isOpen)
        #expect(!IssueStatus.resolved.isOpen)
    }
}

struct DecisionStatusTests {

    @Test func storedValuesNeverChange() {
        #expect(DecisionStatus.allCases.map(\.rawValue) == ["inEffect", "replaced", "withdrawn"])
    }

    /// Helix's connector rejected "Replaced" because it only knew "superseded".
    @Test(arguments: [("Replaced", DecisionStatus.replaced), ("in effect", .inEffect),
                      ("inEffect", .inEffect), (" WITHDRAWN ", .withdrawn)])
    func matchesStoredOrShownNames(text: String, expected: DecisionStatus) {
        #expect(DecisionStatus(matching: text) == expected)
    }

    @Test func rejectsUnknownWords() {
        #expect(DecisionStatus(matching: "superseded") == nil)
        #expect(DecisionStatus(matching: "") == nil)
    }
}

struct BuildStatusTests {

    /// Stored values match the stage names (Helix stored "Draft"/"Active" for Shaping/Building).
    @Test func storedValuesNeverChange() {
        #expect(BuildStatus.allCases.map(\.rawValue) == ["idea", "shaping", "building", "hardening", "paused", "shipped"])
    }

    @Test func buildingAndHardeningCountAsInProgress() {
        #expect(BuildStatus.allCases.filter(\.isInProgress) == [.building, .hardening])
    }

    @Test func groupedListsPutTheClosestToShippingFirst() {
        let ordered = BuildStatus.allCases.sorted { $0.sortPriority < $1.sortPriority }
        #expect(ordered == [.hardening, .building, .paused, .shaping, .idea, .shipped])
    }

    @Test func everyStageHasANameHintAndIcon() {
        #expect(Set(BuildStatus.allCases.map(\.displayName)).count == 6)
        #expect(BuildStatus.allCases.allSatisfy { !$0.exitHint.isEmpty && !$0.systemImage.isEmpty })
        #expect(BuildStatus.defaultStatus == .shaping)
    }
}
