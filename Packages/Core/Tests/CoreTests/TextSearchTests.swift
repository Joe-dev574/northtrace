import Testing
@testable import Core

struct TextSearchTests {

    @Test func everyWordInAnyOrderIgnoringCaseAndAccents() {
        let fields = ["Crash on launch", "Only on the iPad, at the Café"]
        #expect(TextSearch.matches("ipad crash", in: fields))
        #expect(TextSearch.matches("CAFE", in: fields))
        #expect(!TextSearch.matches("crash android", in: fields))
        #expect(TextSearch.matches("   ", in: fields))     // a blank query matches everything
    }
}
