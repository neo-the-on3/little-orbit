import Foundation
import LittleOrbitDomain
import LittleOrbitFeatures
import LittleOrbitPersistence
import Testing

/// UI Designer on #368: “Using your choices from the last file with these columns.” stays on the Columns step after
/// a choice is changed, so the sheet doesn't jump while it's edited. A Debit & Credit file keeps it under the file
/// summary, after its banner. Files and names are made up.
@Suite("CSV import: the remembered-choices note stays while choices change (#30 I14)")
@MainActor
struct CSVImportRememberedNoteTests {
    typealias F = CSVFixture  // swiftlint:disable:this type_name
    typealias R = CSVImportRememberedChoicesTests  // swiftlint:disable:this type_name
    typealias D = CSVImportRememberedDebitAndCreditTests  // swiftlint:disable:this type_name

    @Test("A generic file keeps the note after its field, date format and separator change, and after Back")
    func noteStaysForGenericFile() async throws {
        let repository = try F.repository()
        let useCases = R.useCases(repository)
        _ = try await R.importRiverstone(with: useCases, repository: repository)

        let model = await R.open(R.harbor, "harbor_nov.csv", with: useCases)
        #expect(model.rememberedChoicesNote == R.note)
        model.setField(.description, forColumn: 1)
        #expect(model.rememberedChoicesNote == R.note)
        model.dateOrder = .monthDayYear
        #expect(model.rememberedChoicesNote == R.note)
        model.decimalSeparator = .period
        #expect(model.rememberedChoicesNote == R.note)
        await model.next()
        #expect(model.step == .account)
        model.back()
        #expect(model.step == .columns)
        #expect(model.rememberedChoicesNote == R.note)
    }

    @Test("A Debit & Credit file keeps its banner and the note after a column's field changes")
    func noteStaysForDebitAndCredit() async throws {
        let repository = try F.repository()
        let useCases = D.useCases(repository)
        try await D.importOctober(useCases, repository)

        let model = await R.open(D.november, "dc_export_nov.csv", with: useCases)
        let banner = try #require(model.formatNote)
        #expect(model.rememberedChoicesNote == R.note)
        model.setField(.payee, forColumn: 3)
        model.setField(nil, forColumn: 4)
        #expect(model.columnRows[3].field == .payee)
        #expect(model.formatNote == banner)
        #expect(model.rememberedChoicesNote == R.note)
    }
}
