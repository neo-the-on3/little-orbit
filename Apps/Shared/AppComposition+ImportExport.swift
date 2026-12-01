// CSV import and export's part of the composition root (#30), moved out of RootView.swift so that file stays
// under 500 lines. The watch has no import or export (D345).
#if os(iOS) || os(macOS)
    import LittleOrbitDomain
    import LittleOrbitFeatures
    import LittleOrbitPersistence

    extension AppComposition {
        /// CSV import and export (#30), with the Debit & Credit preset (#60). An import or Undo Import reloads every
        /// window through `updates`, like a transaction change. The Columns step's remembered choices per header
        /// layout are an app setting in UserDefaults, so they survive a relaunch (D387.5).
        static func makeImportExport(repository: any LedgerRepository, updates: LedgerUpdates) -> ImportExportFeature {
            ImportExportFeature(
                useCases: ImportExportUseCases(
                    importing: ImportUseCases(
                        repository: repository,
                        formats: ImportFormats(specific: [DebitAndCreditFormat()]),
                        rememberedChoices: UserDefaultsImportChoicesMemory(),
                    ),
                    exporting: DefaultExportTransactionsUseCase(repository: repository),
                ),
                updates: updates,
            )
        }
    }
#endif
