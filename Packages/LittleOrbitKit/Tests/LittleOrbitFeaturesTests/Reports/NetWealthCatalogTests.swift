import Foundation
import Testing

/// The net wealth report's wording is in the String Catalog, each entry with its English value.
@Suite("Net wealth String Catalog entries (#184 slice 6)")
struct NetWealthCatalogTests {
    @Test("Every net wealth key is a catalog entry whose English value is the key")
    func entries() throws {
        let entries = try StringCatalogTests.entries()
        let keys = [
            "How is my net wealth changing?", "Net Wealth", "Last 6 Months", "Net wealth at the end of %1$@ · %2$@",
            "Up %1$@ since %2$@", "Down %1$@ since %2$@", "No change since %@", "%1$@ from %2$@", "No change from %@",
            "Net wealth", "Change", "No Net Wealth to Show", "Accounts you include in net wealth will appear here.",
            "Only %@ accounts that count toward net wealth are listed.",
        ]
        for key in keys {
            #expect(entries[key] == [key], "\(key) is one entry with its English value")
        }
        let replaced = "Only %1$@ accounts included in net wealth are listed because the report shows %1$@."
        #expect(entries[replaced] == nil, "The first footer wording is gone (UI Designer's sign-off on #361)")
    }

    @Test("The table's Month and Net Wealth columns are their own keys, so they can't clash")
    func columnKeys() throws {
        let entries = try StringCatalogTests.entries()
        #expect(entries["report.column.month"] == ["Month"])
        #expect(entries["report.netWealth.column"] == ["Net Wealth"])
    }
}
