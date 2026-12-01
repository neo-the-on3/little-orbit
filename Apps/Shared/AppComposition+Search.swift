#if os(iOS) || os(macOS)
    import Foundation
    import LittleOrbitDomain
    import LittleOrbitFeatures

    @MainActor
    extension AppComposition {
        /// Search's store read (#28). In Debug builds, `-LittleOrbitSearchReadFails YES` (or `NO`) wraps it in
        /// `SearchReadFailureSwitch`, so the search screen can make the read fail and show Try Again (D454). Not in
        /// release builds.
        static func makeSearch(repository: any LedgerRepository) -> any SearchTransactionsUseCase {
            let search = DefaultSearchTransactionsUseCase(repository: repository)
            #if DEBUG
                return SearchReadFailureSwitch.applying(to: search, arguments: ProcessInfo.processInfo.arguments)
            #else
                return search
            #endif
        }
    }
#endif
