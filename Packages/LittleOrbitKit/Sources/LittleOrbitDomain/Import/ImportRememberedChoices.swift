import Foundation

/// A file's header layout (D387.5): its column names in order, each trimmed and compared case-insensitively, so
/// ` date , details , amount ` is the same layout as `Date,Details,Amount`. A different name, count or order is a
/// different layout.
public struct ImportHeaderLayout: Hashable, Sendable, Codable {
    /// The normalised column names, in the file's order.
    public let columns: [String]

    public init(header: [String]) {
        columns = header.map { name in
            name.trimmingCharacters(in: .whitespacesAndNewlines)
                .folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        }
    }
}

/// What the Columns step remembers for a header layout after an import (D387.5): the column mapping, the date
/// format and the decimal separator. Nothing else, such as the target account or Match choices, is kept.
public struct ImportRememberedChoices: Equatable, Sendable, Codable {
    public var mapping: ImportColumnMapping
    public var dateOrder: ImportDateOrder
    public var decimalSeparator: ImportDecimalSeparator

    public init(mapping: ImportColumnMapping, dateOrder: ImportDateOrder, decimalSeparator: ImportDecimalSeparator) {
        self.mapping = mapping
        self.dateOrder = dateOrder
        self.decimalSeparator = decimalSeparator
    }

    /// The mapping without columns the layout doesn't have, so a stored entry can never point past the header.
    public func fitted(to layout: ImportHeaderLayout) -> Self {
        var fitted = self
        fitted.mapping = ImportColumnMapping(mapping.fieldsByColumn.filter { layout.columns.indices.contains($0.key) })
        return fitted
    }
}

/// Remembered choices per header layout (D387.5). They're a setting, like import rules (D278): kept outside the
/// ledger, so Undo Import keeps them, and changing them never ends Undo Import. Only a finished import writes
/// them; Cancel, including Cancel while a large file is read (D387.7), remembers nothing.
@MainActor
public protocol ImportChoicesMemory: AnyObject {
    func choices(for layout: ImportHeaderLayout) -> ImportRememberedChoices?
    func remember(_ choices: ImportRememberedChoices, for layout: ImportHeaderLayout)
}

/// The most recently used layouts first, at most `limit` of them, so the setting stays small. Shared by the
/// in-memory and stored implementations.
public struct ImportRememberedLayouts: Equatable, Sendable, Codable {
    public static let limit = 20

    struct Entry: Equatable, Sendable, Codable {
        var layout: ImportHeaderLayout
        var choices: ImportRememberedChoices
    }

    var entries: [Entry] = []

    public init() {}

    public func choices(for layout: ImportHeaderLayout) -> ImportRememberedChoices? {
        entries.first { $0.layout == layout }?.choices.fitted(to: layout)
    }

    public mutating func remember(_ choices: ImportRememberedChoices, for layout: ImportHeaderLayout) {
        entries.removeAll { $0.layout == layout }
        entries.insert(Entry(layout: layout, choices: choices.fitted(to: layout)), at: 0)
        if entries.count > Self.limit {
            entries.removeLast(entries.count - Self.limit)
        }
    }

    public var count: Int {
        entries.count
    }
}

/// Remembered choices held in memory, for previews, tests, and until the composition root passes a stored one.
@MainActor
public final class InMemoryImportChoicesMemory: ImportChoicesMemory {
    public private(set) var layouts = ImportRememberedLayouts()

    public init() {}

    public func choices(for layout: ImportHeaderLayout) -> ImportRememberedChoices? {
        layouts.choices(for: layout)
    }

    public func remember(_ choices: ImportRememberedChoices, for layout: ImportHeaderLayout) {
        layouts.remember(choices, for: layout)
    }
}
