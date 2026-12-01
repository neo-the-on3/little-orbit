import Foundation
import LittleOrbitDomain
import Testing

@testable import LittleOrbitPersistence

/// D387.5: remembered import choices are an app setting, read back after a relaunch.
@MainActor
@Suite("Remembered import choices in app settings (D387.5)")
struct UserDefaultsImportChoicesMemoryTests {
    private func defaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "import-choices-\(UUID().uuidString)"))
    }

    private let layout = ImportHeaderLayout(header: ["Date", "Details", "Amount"])
    private let choices = ImportRememberedChoices(
        mapping: ImportColumnMapping([0: .date, 1: .payee, 2: .amount]),
        dateOrder: .dayMonthYear,
        decimalSeparator: .comma,
    )

    @Test("Nothing stored is nothing remembered; saved choices are read back after a relaunch")
    func savedAndReadBack() throws {
        let defaults = try defaults()
        let memory = UserDefaultsImportChoicesMemory(defaults: defaults)
        #expect(memory.choices(for: layout) == nil)
        memory.remember(choices, for: layout)
        let relaunched = UserDefaultsImportChoicesMemory(defaults: defaults)
        #expect(relaunched.choices(for: ImportHeaderLayout(header: [" date ", " details ", " amount "])) == choices)
        #expect(relaunched.choices(for: ImportHeaderLayout(header: ["Date", "Amount"])) == nil)
    }

    @Test("A stored value that can't be read is nothing remembered, and the next import replaces it")
    func unreadableValue() throws {
        let defaults = try defaults()
        defaults.set(Data("not json".utf8), forKey: UserDefaultsImportChoicesMemory.key)
        let memory = UserDefaultsImportChoicesMemory(defaults: defaults)
        #expect(memory.choices(for: layout) == nil)
        memory.remember(choices, for: layout)
        #expect(UserDefaultsImportChoicesMemory(defaults: defaults).choices(for: layout) == choices)
    }
}
