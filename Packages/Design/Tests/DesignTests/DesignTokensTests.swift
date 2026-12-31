import Testing
@testable import Design

struct DesignTokensTests {

    /// The spacing scale grows step by step and stays on the 4-point grid.
    @Test func spacingIsAscendingOnTheFourPointGrid() {
        let scale = [Spacing.xs, Spacing.sm, Spacing.md, Spacing.lg, Spacing.xl]
        #expect(scale == scale.sorted())
        #expect(Set(scale).count == scale.count)
        #expect(scale.allSatisfy { $0.truncatingRemainder(dividingBy: 4) == 0 })
    }

    @Test func chipsAreRoundedLessThanCards() {
        #expect(Radius.chip < Radius.card)
    }

    /// The prominent badge is bigger and slightly stronger than the inline one.
    @Test func prominentBadgeOutweighsInline() {
        let inline = StatusBadge.Size.inline
        let prominent = StatusBadge.Size.prominent
        #expect(prominent.horizontalPadding > inline.horizontalPadding)
        #expect(prominent.verticalPadding > inline.verticalPadding)
        #expect(prominent.backgroundOpacity > inline.backgroundOpacity)
    }
}
