import Foundation
import LittleOrbitDomain
import LittleOrbitFeatures
import LittleOrbitPersistence
import Testing

/// #30 I14, #189 check 10 (D387.5): the Columns step's choices are remembered per header layout after an import.
/// Files and names are made up. The region is en_US, so without remembered choices these files read as MM/DD and
/// a period decimal, and Details is the description.
@Suite("CSV import: remembered choices per header layout (#30 I14, D387.5)")
@MainActor
struct CSVImportRememberedChoicesTests {
    typealias F = CSVFixture  // swiftlint:disable:this type_name

    static let unitedStates = Locale(identifier: "en_US")
    static let note = "Using your choices from the last file with these columns."

    /// “riverstone_oct.csv”: `Date,Details,Amount`, dates that read either way, comma decimals.
    static let riverstone = """
        Date,Details,Amount
        05/10/2026,Corner Bakery,"-450,00"
        07/10/2026,StreamBox,"-649,00"
        09/10/2026,Metro Card,"-200,00"
        """

    /// “harbor_nov.csv”: the same columns with spaces and in lowercase; whole amounts settle no separator.
    static let harbor =
        " date , details , amount \n"
        + "03/11/2026,Corner Bakery,-450\n"
        + "04/11/2026,Lantern Tea House,-95\n"

    static func useCases(_ repository: InMemoryLedgerRepository) -> ImportUseCases {
        ImportUseCases(repository: repository, rememberedChoices: InMemoryImportChoicesMemory())
    }

    static func model(_ useCases: ImportUseCases) -> CSVImportViewModel {
        CSVImportViewModel(
            useCases: useCases,
            defaultCurrency: "INR",
            locale: unitedStates,
            timeZone: F.zone,
            overlayPause: {},
        )
    }

    static func open(_ text: String, _ name: String, with useCases: ImportUseCases) async -> CSVImportViewModel {
        let model = model(useCases)
        await model.open(data: Data(text.utf8), fileName: name)
        return model
    }

    /// Columns → Which account → (Match) → Review → Import, into Everyday Savings.
    static func importAll(_ model: CSVImportViewModel, repository: InMemoryLedgerRepository) async throws {
        await model.next()
        if model.step == .account {
            model.targetAccountID = try F.account("Everyday Savings", in: repository).id
            await model.next()
        }
        if model.step == .match {
            await model.next()
        }
        #expect(model.step == .review)
        await model.commit()
        #expect(model.step == .summary)
    }

    /// The first file imported with day-month-year, a comma decimal and Details as the payee.
    static func importRiverstone(
        with useCases: ImportUseCases,
        repository: InMemoryLedgerRepository,
    ) async throws -> CSVImportViewModel {
        let model = await open(riverstone, "riverstone_oct.csv", with: useCases)
        #expect(model.rememberedChoicesNote == nil)
        model.dateOrder = .dayMonthYear
        model.decimalSeparator = .comma
        model.setField(.payee, forColumn: 1)
        try await importAll(model, repository: repository)
        return model
    }

    @Test("Without remembered choices, harbor_nov.csv opens with its suggested columns and detected format")
    func startsFreshWithoutMemory() async throws {
        let model = await Self.open(Self.harbor, "harbor_nov.csv", with: Self.useCases(try F.repository()))
        #expect(model.columnRows.map(\.field) == [.date, .description, .amount])
        #expect(model.dateOrder == .monthDayYear)
        #expect(model.decimalSeparator == .period)
        #expect(model.rememberedChoicesNote == nil)
    }

    @Test(
        "Given riverstone_oct.csv was imported, the same columns trimmed and lowercased open pre-filled, with the note"
    )
    func sameLayoutIsPrefilled() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        _ = try await Self.importRiverstone(with: useCases, repository: repository)

        let model = await Self.open(Self.harbor, "harbor_nov.csv", with: useCases)
        #expect(model.step == .columns)
        #expect(model.columnRows.map(\.field) == [.date, .payee, .amount])
        #expect(model.dateOrder == .dayMonthYear)
        #expect(model.decimalSeparator == .comma)
        #expect(model.rememberedChoicesNote == Self.note)
        #expect(model.previewLines.first?.row == "Row 2")
    }

    @Test("Every pre-filled choice can be changed, and the next import remembers the changed ones")
    func choicesCanBeChanged() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        _ = try await Self.importRiverstone(with: useCases, repository: repository)

        let model = await Self.open(Self.harbor, "harbor_nov.csv", with: useCases)
        model.dateOrder = .monthDayYear
        model.decimalSeparator = .period
        model.setField(.description, forColumn: 1)
        #expect(model.columnRows.map(\.field) == [.date, .description, .amount])
        #expect(model.dateOrder == .monthDayYear)
        #expect(model.decimalSeparator == .period)
        try await Self.importAll(model, repository: repository)
        let dates = try repository.transactions().filter { $0.payeeID == nil }.map(\.date)
        #expect(dates.count == 2)

        let next = await Self.open(Self.riverstone, "riverstone_oct.csv", with: useCases)
        #expect(next.columnRows.map(\.field) == [.date, .description, .amount])
        #expect(next.dateOrder == .monthDayYear)
        #expect(next.decimalSeparator == .period)
        #expect(next.rememberedChoicesNote == Self.note)
    }

    @Test(
        "A different header starts fresh: another name, an extra column or another order",
        arguments: [
            "Date,Description,Amount\n05/10/2026,Corner Bakery,-450",
            "Date,Details,Amount,Balance\n05/10/2026,Corner Bakery,-450,1000",
            "Date,Amount,Details\n05/10/2026,-450,Corner Bakery",
        ],
    )
    func differentHeaderStartsFresh(text: String) async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        _ = try await Self.importRiverstone(with: useCases, repository: repository)

        let model = await Self.open(text, "other.csv", with: useCases)
        #expect(model.rememberedChoicesNote == nil)
        #expect(!model.columnRows.contains { $0.field == .payee })
        #expect(model.dateOrder == .monthDayYear)
        #expect(model.decimalSeparator == .period)
    }

    @Test("Undo Import of either file keeps the remembered choices")
    func undoKeepsChoices() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        let first = try await Self.importRiverstone(with: useCases, repository: repository)
        first.undo()
        #expect(first.isUndone)
        #expect(try repository.transactions().isEmpty)

        let second = await Self.open(Self.harbor, "harbor_nov.csv", with: useCases)
        #expect(second.rememberedChoicesNote == Self.note)
        try await Self.importAll(second, repository: repository)
        second.undo()
        #expect(second.isUndone)
        #expect(try repository.transactions().isEmpty)

        let third = await Self.open(Self.riverstone, "riverstone_oct.csv", with: useCases)
        #expect(third.columnRows.map(\.field) == [.date, .payee, .amount])
        #expect(third.dateOrder == .dayMonthYear)
        #expect(third.decimalSeparator == .comma)
        #expect(third.rememberedChoicesNote == Self.note)
    }

    @Test("Cancel remembers nothing: choices made on a closed sheet aren't kept (D387.7)")
    func cancelRemembersNothing() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        let model = await Self.open(Self.riverstone, "riverstone_oct.csv", with: useCases)
        model.dateOrder = .dayMonthYear
        model.decimalSeparator = .comma
        model.setField(.payee, forColumn: 1)
        await model.next()
        model.close()

        let next = await Self.open(Self.harbor, "harbor_nov.csv", with: useCases)
        #expect(next.rememberedChoicesNote == nil)
        #expect(next.columnRows.map(\.field) == [.date, .description, .amount])
        #expect(try repository.transactions().isEmpty)
    }

    @Test("A remembered date format the new file's dates can't be read with gives way to the detected one")
    func unreadableRememberedDateOrder() async throws {
        let repository = try F.repository()
        let useCases = Self.useCases(repository)
        _ = try await Self.importRiverstone(with: useCases, repository: repository)

        let model = await Self.open("Date,Details,Amount\n10/25/2026,Corner Bakery,-450", "us.csv", with: useCases)
        #expect(model.dateOrder == .monthDayYear)
        #expect(model.columnRows.map(\.field) == [.date, .payee, .amount])
        #expect(model.decimalSeparator == .comma)
        #expect(model.rememberedChoicesNote == Self.note)
    }
}
