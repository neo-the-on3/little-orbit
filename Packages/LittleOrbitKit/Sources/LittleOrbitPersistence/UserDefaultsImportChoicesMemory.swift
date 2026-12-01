import Foundation
import LittleOrbitDomain

/// Remembered import choices per header layout (D387.5) in app settings, so they survive a relaunch. They're a
/// setting, not ledger data: Undo Import and a restore leave them as they are. A stored value that can't be read,
/// such as one from a later version, counts as nothing remembered, and the next import writes a fresh one.
@MainActor
public final class UserDefaultsImportChoicesMemory: ImportChoicesMemory {
    static let key = "import.rememberedChoices"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func choices(for layout: ImportHeaderLayout) -> ImportRememberedChoices? {
        stored.choices(for: layout)
    }

    public func remember(_ choices: ImportRememberedChoices, for layout: ImportHeaderLayout) {
        var layouts = stored
        layouts.remember(choices, for: layout)
        guard let data = try? JSONEncoder().encode(layouts) else { return }
        defaults.set(data, forKey: Self.key)
    }

    private var stored: ImportRememberedLayouts {
        guard let data = defaults.data(forKey: Self.key),
            let layouts = try? JSONDecoder().decode(ImportRememberedLayouts.self, from: data)
        else {
            return ImportRememberedLayouts()
        }
        return layouts
    }
}
