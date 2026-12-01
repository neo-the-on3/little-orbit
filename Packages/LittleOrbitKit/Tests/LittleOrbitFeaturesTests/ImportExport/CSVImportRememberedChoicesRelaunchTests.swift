import Foundation
import LittleOrbitDomain
import LittleOrbitFeatures
import LittleOrbitPersistence
import Testing

/// D387.5: remembered choices are an app setting, so they survive a relaunch. The app's composition root isn't in
/// a test target, so its wiring is pinned by reading its source, as other app-file checks here do.
@Suite("CSV import: remembered choices survive a relaunch (#30 I14, D387.5)")
@MainActor
struct CSVImportRememberedChoicesRelaunchTests {
    typealias R = CSVImportRememberedChoicesTests  // swiftlint:disable:this type_name

    static let appShared = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "../../Apps/Shared")

    /// The source without comment lines, so a comment can't satisfy or break a check.
    static func code(_ name: String) throws -> String {
        let source = try String(contentsOf: appShared.appending(path: name), encoding: .utf8)
        return
            source
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    @Test("The app's import use cases keep remembered choices in UserDefaults, not only in memory")
    func compositionUsesStoredMemory() throws {
        let code = try Self.code("AppComposition+ImportExport.swift")
        let importing = try #require(code.range(of: "ImportUseCases("))
        let wiring = try #require(code.range(of: "rememberedChoices: UserDefaultsImportChoicesMemory()"))
        #expect(importing.upperBound < wiring.lowerBound)
        #expect(code.components(separatedBy: "ImportUseCases(").count == 2)
        #expect(!code.contains("InMemoryImportChoicesMemory"))
        #expect(code.contains("static func makeImportExport("))
        #expect(!(try Self.code("RootView.swift")).contains("func makeImportExport("))
    }

    @Test("Given riverstone_oct.csv was imported, after a relaunch harbor_nov.csv still opens pre-filled")
    func survivesRelaunch() async throws {
        let suite = "import-choices-relaunch-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = try CSVFixture.repository()
        let firstLaunch = ImportUseCases(
            repository: repository,
            rememberedChoices: UserDefaultsImportChoicesMemory(defaults: defaults),
        )
        _ = try await R.importRiverstone(with: firstLaunch, repository: repository)

        let relaunched = ImportUseCases(
            repository: repository,
            rememberedChoices: UserDefaultsImportChoicesMemory(defaults: defaults),
        )
        let model = await R.open(R.harbor, "harbor_nov.csv", with: relaunched)
        #expect(model.columnRows.map(\.field) == [.date, .payee, .amount])
        #expect(model.dateOrder == .dayMonthYear)
        #expect(model.decimalSeparator == .comma)
        #expect(model.rememberedChoicesNote == R.note)
    }
}
