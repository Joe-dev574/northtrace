import Testing
@testable import Core

struct NoteExportTests {

    @Test func filenamesKeepTheTitleAndDropWhatMacOSRefuses() {
        #expect(NoteExport.filename(forTitle: "Plan: May/June") == "Plan- May-June")
        #expect(NoteExport.filename(forTitle: "  ") == "Untitled Note")
        #expect(NoteExport.filename(forTitle: ".hidden") == "hidden")
        #expect(NoteExport.filename(forTitle: "Café & Co") == "Café & Co")
    }

    /// A title that follows the first line would otherwise appear twice.
    @Test func theTitleIsAddedOnlyWhenTheTextDoesntStartWithIt() {
        #expect(NoteExport.plainText(title: "Groceries", text: "Milk\nBread") == "Groceries\n\nMilk\nBread")
        #expect(NoteExport.plainText(title: "Groceries", text: "\nGroceries\nMilk") == "\nGroceries\nMilk")
        #expect(NoteExport.plainText(title: "Groceries", text: "# Groceries\nMilk") == "# Groceries\nMilk")
        #expect(NoteExport.plainText(title: "", text: "Milk") == "Milk")
    }

    @Test func markdownFilesGetAHeadingTitle() {
        #expect(NoteExport.markdown(title: "Ideas", text: "- one") == "# Ideas\n\n- one")
        #expect(NoteExport.markdown(title: "Ideas", text: "# Ideas\n- one") == "# Ideas\n- one")
    }
}
