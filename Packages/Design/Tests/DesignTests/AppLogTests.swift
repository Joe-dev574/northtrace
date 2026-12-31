import Testing
@testable import Design

struct AppLogTests {

    /// The subsystem must stay the bundle id, or Console.app filters stop matching.
    @Test func subsystemIsTheBundleID() {
        #expect(AppLog.subsystem == "com.tnt.northTrace")
    }

    /// Two categories with the same name would mix unrelated logs together.
    @Test func categoryNamesAreUnique() {
        #expect(Set(AppLog.categories).count == AppLog.categories.count)
    }
}
