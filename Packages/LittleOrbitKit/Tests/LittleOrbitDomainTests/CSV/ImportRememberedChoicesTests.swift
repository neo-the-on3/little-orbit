import Foundation
import Testing

@testable import LittleOrbitDomain

/// D387.5: a header layout is the same column names in the same order, trimmed and case-insensitive.
@Suite("Import header layouts and remembered choices (D387.5)")
@MainActor
struct ImportRememberedChoicesTests {
    static let choices = ImportRememberedChoices(
        mapping: ImportColumnMapping([0: .date, 1: .payee, 2: .amount]),
        dateOrder: .dayMonthYear,
        decimalSeparator: .comma,
    )

    @Test("Spaces around names and their case don't change the layout")
    func trimmedAndCaseInsensitive() {
        let layout = ImportHeaderLayout(header: ["Date", "Details", "Amount"])
        #expect(ImportHeaderLayout(header: [" date ", " details ", " amount "]) == layout)
        #expect(ImportHeaderLayout(header: ["DATE", "DETAILS\t", "\u{00A0}Amount"]) == layout)
    }

    @Test(
        "Another name, count or order is another layout",
        arguments: [["Date", "Description", "Amount"], ["Date", "Details"], ["Date", "Amount", "Details"]],
    )
    func otherLayouts(header: [String]) {
        #expect(ImportHeaderLayout(header: header) != ImportHeaderLayout(header: ["Date", "Details", "Amount"]))
    }

    @Test("The latest choices for a layout replace the earlier ones")
    func latestWins() {
        let memory = InMemoryImportChoicesMemory()
        let layout = ImportHeaderLayout(header: ["Date", "Details", "Amount"])
        #expect(memory.choices(for: layout) == nil)
        memory.remember(Self.choices, for: layout)
        var changed = Self.choices
        changed.dateOrder = .monthDayYear
        memory.remember(changed, for: layout)
        #expect(memory.choices(for: layout) == changed)
        #expect(memory.layouts.count == 1)
    }

    @Test("At most 20 layouts are kept; the least recently imported one goes first")
    func keepsMostRecent() {
        var layouts = ImportRememberedLayouts()
        for index in 0...ImportRememberedLayouts.limit {
            layouts.remember(Self.choices, for: ImportHeaderLayout(header: ["Date", "Amount", "Note \(index)"]))
        }
        #expect(layouts.count == ImportRememberedLayouts.limit)
        #expect(layouts.choices(for: ImportHeaderLayout(header: ["Date", "Amount", "Note 0"])) == nil)
        #expect(layouts.choices(for: ImportHeaderLayout(header: ["Date", "Amount", "Note 1"])) != nil)
    }

    @Test("A remembered column past the header is dropped")
    func fittedToHeader() {
        var layouts = ImportRememberedLayouts()
        let wide = ImportRememberedChoices(
            mapping: ImportColumnMapping([0: .date, 2: .amount, 5: .notes]),
            dateOrder: .yearMonthDay,
            decimalSeparator: .period,
        )
        let layout = ImportHeaderLayout(header: ["Date", "Details", "Amount"])
        layouts.remember(wide, for: layout)
        #expect(layouts.choices(for: layout)?.mapping == ImportColumnMapping([0: .date, 2: .amount]))
    }
}
