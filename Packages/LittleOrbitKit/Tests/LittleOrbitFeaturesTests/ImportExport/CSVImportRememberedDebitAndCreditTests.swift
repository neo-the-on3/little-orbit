import Foundation
import LittleOrbitDomain
import LittleOrbitFeatures
import LittleOrbitPersistence
import Testing

/// Product Manager's DC1 to DC5 on #368 (D387.5, D44, #60): a Debit & Credit export remembers only its column
/// fields, as its date and amount formats are fixed; a bank statement's Expense and Income columns are part of the
/// remembered mapping. Files and names are made up.
@Suite("CSV import: remembered choices for Debit & Credit and debit/credit files (#30 I14, DC1 to DC5)")
@MainActor
struct CSVImportRememberedDebitAndCreditTests {
    typealias F = CSVFixture  // swiftlint:disable:this type_name
    typealias R = CSVImportRememberedChoicesTests  // swiftlint:disable:this type_name

    static let header = #""Date","Description","Category","Payee","Notes","Account","Transfer Account","Amount""#

    /// “dc_export_oct.csv”.
    static let october = """
        \(header)
        "2026-10-20 09:15:00","Morning coffee","Coffee","Corner Bakery","","Everyday Savings","","-180.00"
        "2026-10-21 18:00:00","Streaming","Subscriptions","StreamBox","","Everyday Savings","","-649.00"
        """

    /// “dc_export_nov.csv”: the same header.
    static let november = """
        \(header)
        "2026-11-05 09:15:00","Groceries","Food","Corner Bakery","","Everyday Savings","","-1,250.00"
        """

    /// The same eight columns, Amount first.
    static let reordered = """
        "Amount","Date","Description","Category","Payee","Notes","Account","Transfer Account"
        "-95.00","2026-11-06 12:00:00","Tea","Food","Lantern Tea House","","Everyday Savings",""
        """

    static func useCases(_ repository: InMemoryLedgerRepository) -> ImportUseCases {
        ImportUseCases(
            repository: repository,
            formats: ImportFormats(specific: [DebitAndCreditFormat()]),
            rememberedChoices: InMemoryImportChoicesMemory(),
        )
    }

    /// Imports “dc_export_oct.csv” with Payee set to “Don't Import”.
    static func importOctober(_ useCases: ImportUseCases, _ repository: InMemoryLedgerRepository) async throws {
        let model = await R.open(october, "dc_export_oct.csv", with: useCases)
        #expect(model.isDebitAndCredit)
        #expect(model.rememberedChoicesNote == nil)
        #expect(model.columnRows[3].field == .payee)
        model.setField(nil, forColumn: 3)
        try await R.importAll(model, repository: repository)
    }

    /// The Columns step of a remembered Debit & Credit file: both notes, Payee off, no format pickers.
    static func expectRememberedDebitAndCredit(_ model: CSVImportViewModel) {
        #expect(model.isDebitAndCredit)
        #expect(model.formatNote != nil)
        #expect(model.rememberedChoicesNote == R.note)
        #expect(
            model.columnRows.map(\.field) == [
                .date, .description, .category, nil, .notes, .account, .toAccount, .amount,
            ]
        )
        #expect(!model.showsReadFormat)
    }

    static func day(_ date: Date) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = F.zone
        return calendar.dateComponents([.year, .month, .day], from: date)
    }

    @Test("DC1: dc_export_nov.csv opens with the banner, the note and Payee off, and reads with the fixed formats")
    func debitAndCreditRemembersFields() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        try await Self.importOctober(useCases, repository)

        let model = await R.open(Self.november, "dc_export_nov.csv", with: useCases)
        Self.expectRememberedDebitAndCredit(model)
        try await R.importAll(model, repository: repository)
        let row = try #require(try repository.transactions().first { $0.amount == 1250 })
        #expect(row.type == .expense)
        #expect(row.payeeID == nil)
        #expect(Self.day(row.date) == DateComponents(year: 2026, month: 11, day: 5))
    }

    @Test("DC1: a stored date format and comma decimal don't change a Debit & Credit file's fixed formats")
    func storedFormatsIgnoredForDebitAndCredit() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        let open = await R.open(Self.november, "dc_export_nov.csv", with: useCases)
        var mapping = open.mapping
        mapping.assign(nil, to: 3)
        open.close()
        useCases.rememberedChoices.remember(
            ImportRememberedChoices(mapping: mapping, dateOrder: .monthDayYear, decimalSeparator: .comma),
            for: ImportHeaderLayout(header: open.columnRows.map(\.header)),
        )

        let model = await R.open(Self.november, "dc_export_nov.csv", with: useCases)
        Self.expectRememberedDebitAndCredit(model)
        try await R.importAll(model, repository: repository)
        let row = try #require(try repository.transactions().first)
        #expect(row.amount == 1250)
        #expect(row.type == .expense)
        #expect(Self.day(row.date) == DateComponents(year: 2026, month: 11, day: 5))
    }

    @Test("DC2: the same eight columns in another order get the preset's own mapping, without the note")
    func reorderedDebitAndCreditStartsFresh() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        try await Self.importOctober(useCases, repository)

        let model = await R.open(Self.reordered, "dc_export_reordered.csv", with: useCases)
        #expect(model.isDebitAndCredit)
        #expect(model.formatNote != nil)
        #expect(model.rememberedChoicesNote == nil)
        #expect(
            model.columnRows.map(\.field) == [
                .amount, .date, .description, .category, .payee, .notes, .account, .toAccount,
            ]
        )
    }

    /// “Everyday Savings statement.csv”: debit and credit columns, dates that read either way.
    static let statement = """
        Date,Narration,Debit,Credit
        03/10/2026,Metro Card,200.00,
        04/10/2026,Refund,,50.00
        """

    /// Imports the statement with Debit as Expense Amount, Credit as Income Amount, day-month-year and Period.
    static func importStatement(_ useCases: ImportUseCases, _ repository: InMemoryLedgerRepository) async throws {
        let model = await R.open(statement, "Everyday Savings statement.csv", with: useCases)
        model.setField(.expenseAmount, forColumn: 2)
        model.setField(.incomeAmount, forColumn: 3)
        model.dateOrder = .dayMonthYear
        model.decimalSeparator = .period
        try await R.importAll(model, repository: repository)
    }

    @Test("DC3: a statement with the same columns trimmed and lowercased is pre-filled and imports 450.00 on 5 Nov")
    func debitCreditColumnsRemembered() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        try await Self.importStatement(useCases, repository)

        let text = " date , narration , debit , credit \n05/11/2026, Corner Bakery, 450.00, \n"
        let model = await R.open(text, "Everyday Savings statement Dec.csv", with: useCases)
        #expect(model.columnRows.map(\.field) == [.date, .description, .expenseAmount, .incomeAmount])
        #expect(model.dateOrder == .dayMonthYear)
        #expect(model.decimalSeparator == .period)
        #expect(model.rememberedChoicesNote == R.note)
        try await R.importAll(model, repository: repository)
        let row = try #require(try repository.transactions().first { $0.amount == 450 })
        #expect(row.type == .expense)
        #expect(Self.day(row.date) == DateComponents(year: 2026, month: 11, day: 5))
    }

    @Test("DC4: Debit and Credit swapped is another layout, so it starts fresh")
    func swappedDebitCreditStartsFresh() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        try await Self.importStatement(useCases, repository)

        let model = await R.open(
            "Date,Narration,Credit,Debit\n05/11/2026,Corner Bakery,,450.00\n",
            "swapped.csv",
            with: useCases,
        )
        #expect(model.rememberedChoicesNote == nil)
        #expect(model.dateOrder == .monthDayYear)
    }

    @Test("DC5: after Undo Import of dc_export_nov.csv, opening it again still has Payee off")
    func undoKeepsDebitAndCreditFields() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        try await Self.importOctober(useCases, repository)
        let november = await R.open(Self.november, "dc_export_nov.csv", with: useCases)
        try await R.importAll(november, repository: repository)
        november.undo()
        #expect(november.isUndone)

        let again = await R.open(Self.november, "dc_export_nov.csv", with: useCases)
        Self.expectRememberedDebitAndCredit(again)
    }
}
