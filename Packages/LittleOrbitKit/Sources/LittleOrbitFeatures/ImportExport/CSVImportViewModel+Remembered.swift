import Foundation
import LittleOrbitDomain

/// Remembered choices per header layout (D387.5, #30 I14): after an import, the next file with the same column
/// names, trimmed and in any case, opens on the Columns step with the same fields, date format and decimal
/// separator. Every choice can still be changed. Only a finished import writes them, so Cancel remembers nothing.
extension CSVImportViewModel {
    /// “Using your choices from the last file with these columns.” when the Columns step was filled in from them.
    public var rememberedChoicesNote: String? {
        usesRememberedChoices ? ImportExportText.usingRememberedChoices : nil
    }

    /// A newly opened file's first choices: the remembered ones for its layout, otherwise its format's suggested
    /// mapping with the detected date format and decimal separator. A remembered date format the file's dates
    /// can't be read with gives way to the detected one, as it would in the picker.
    func applyFirstChoices(for file: ImportFile) {
        let remembered = useCases.rememberedChoices.choices(for: ImportHeaderLayout(header: file.table.header))
        usesRememberedChoices = remembered != nil
        pickedDateOrder = nil
        pickedSeparator = remembered?.decimalSeparator
        setMapping(remembered?.mapping ?? file.suggestedMapping)
        if let order = remembered?.dateOrder, dateOrderChoices.contains(order) {
            dateOrder = order
        }
    }

    /// Keeps this import's Columns choices for its header layout. Called once the import is saved.
    func rememberChoices() {
        guard let file else { return }
        useCases.rememberedChoices.remember(
            ImportRememberedChoices(mapping: mapping, dateOrder: dateOrder, decimalSeparator: decimalSeparator),
            for: ImportHeaderLayout(header: file.table.header),
        )
    }
}
