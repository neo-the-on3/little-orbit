#if DEBUG
    import Foundation
    import LittleOrbitDomain
    import LittleOrbitFeatures
    import LittleOrbitPersistence
    import Testing

    /// The Debug-only switch that makes search's read fail (follow-up to #28, D454 / #187 check 7), through the
    /// search use case seam the App wraps. Made-up data only: Everyday Savings, Corner Bakery.
    @MainActor
    @Suite("Search read failure switch (Debug)")
    struct SearchReadFailureSwitchTests {
        typealias F = TransactionFeatureFixture  // swiftlint:disable:this type_name

        private func bakeryStore() throws -> InMemoryLedgerRepository {
            let bakery = Payee(name: "Corner Bakery")
            let repository = try F.repository()
            try repository.savePayee(bakery)
            try repository.saveTransaction(F.expense(450, on: F.date(2026, 10, 27), payee: bakery.id))
            return repository
        }

        /// Search wired in as the App does it, from `arguments`, for one account's history.
        private func accountSearch(
            _ repository: InMemoryLedgerRepository,
            arguments: [String],
        ) throws -> TransactionSearchViewModel {
            let feature = TransactionsFeature(
                useCases: TransactionUseCases(repository: repository, categoryNames: CatalogDefaultCategoryNames()),
                search: SearchReadFailureSwitch.applying(
                    to: DefaultSearchTransactionsUseCase(repository: repository),
                    arguments: arguments,
                ),
                locale: F.india,
                timeZone: F.zone,
                now: { F.now },
            )
            let model = try #require(feature.makeSearch(accountID: F.savingsID))
            model.query = "bakery"
            return model
        }

        @Test("The launch argument reads YES, true and 1 as on, anything else as off, and nothing when it's missing")
        func argument() {
            let name = SearchReadFailureSwitch.argument
            #expect(name == "-LittleOrbitSearchReadFails")
            for value in ["YES", "yes", "true", "1"] {
                #expect(SearchReadFailureSwitch.startsOn(in: ["app", name, value]) == true)
            }
            for value in ["NO", "false", "0", "maybe"] {
                #expect(SearchReadFailureSwitch.startsOn(in: ["app", name, value]) == false)
            }
            #expect(SearchReadFailureSwitch.startsOn(in: ["app"]) == nil)
            #expect(SearchReadFailureSwitch.startsOn(in: ["app", name]) == nil)
        }

        @Test("Without the argument search isn't wrapped, so the screen shows no switch and reads as usual")
        func absentWithoutArgument() throws {
            let model = try accountSearch(try bakeryStore(), arguments: ["app"])
            #expect(model.debugReadFailure == nil)
            model.load()
            #expect(model.failure == nil)
            #expect(model.sections.first?.rows.first?.title == "Corner Bakery")
        }

        @Test("Check 1: with the switch on, account search shows Couldn’t Load Transactions with Try Again")
        func onShowsTryAgain() throws {
            let model = try accountSearch(try bakeryStore(), arguments: ["app", "-LittleOrbitSearchReadFails", "YES"])
            let failure = try #require(model.debugReadFailure)
            #expect(failure.isOn)
            model.load()
            #expect(model.failure == SearchFailure(title: "Couldn’t Load Transactions", message: "Try again."))
            #expect(model.tryAgainButton == "Try Again")
            #expect(model.sections.isEmpty)
            #expect(model.summary == nil)
            #expect(model.query == "bakery")
        }

        @Test("Check 2: turning the switch off, then Try Again, shows Corner Bakery −₹450.00 with bakery still typed")
        func offThenTryAgainLoads() throws {
            let model = try accountSearch(try bakeryStore(), arguments: ["app", "-LittleOrbitSearchReadFails", "YES"])
            let failure = try #require(model.debugReadFailure)
            model.load()
            #expect(model.failure != nil)
            failure.isOn = false
            model.retry()
            #expect(model.failure == nil)
            #expect(model.query == "bakery")
            let row = try #require(model.sections.first?.rows.first)
            #expect(row.title == "Corner Bakery")
            #expect(row.compactAmountText == "−₹450.00")
            #expect(failure.reads == 2)
        }

        @Test("Check 3: with the switch still on, Try Again fails again and nothing is written to the store")
        func stillOnFailsAgain() throws {
            let repository = try bakeryStore()
            let before = try repository.transactions()
            let model = try accountSearch(repository, arguments: ["app", "-LittleOrbitSearchReadFails", "YES"])
            let failure = try #require(model.debugReadFailure)
            model.load()
            model.retry()
            #expect(model.failure == SearchFailure(title: "Couldn’t Load Transactions", message: "Try again."))
            #expect(failure.reads == 2)
            #expect(try repository.transactions() == before)
        }

        @Test("NO starts reading as usual with the switch shown; turned on, the next search screen's read fails")
        func startsOffThenOn() throws {
            let repository = try bakeryStore()
            let feature = TransactionsFeature(
                useCases: TransactionUseCases(repository: repository, categoryNames: CatalogDefaultCategoryNames()),
                search: SearchReadFailureSwitch.applying(
                    to: DefaultSearchTransactionsUseCase(repository: repository),
                    arguments: ["app", "-LittleOrbitSearchReadFails", "NO"],
                ),
                locale: F.india,
                timeZone: F.zone,
                now: { F.now },
            )
            let first = try #require(feature.makeSearch(accountID: F.savingsID))
            let shown = try #require(first.debugReadFailure)
            #expect(!shown.isOn)
            first.query = "bakery"
            first.load()
            #expect(first.failure == nil)
            // The screen keeps the store it read, so the switch takes effect at the next read: a search opened again.
            shown.isOn = true
            let again = try #require(feature.makeSearch(accountID: F.savingsID))
            #expect(again.debugReadFailure === shown)
            again.query = "bakery"
            again.load()
            #expect(again.failure == SearchFailure(title: "Couldn’t Load Transactions", message: "Try again."))
            #expect(shown.reads == 2)
        }

        @Test("The switch's label is fixed English and has no String Catalog entry")
        func noCatalogEntry() throws {
            #expect(SearchReadFailureSwitch.title == "Debug: Search Read Fails")
            let entries = try StringCatalogTests.entries()
            #expect(entries[SearchReadFailureSwitch.title] == nil)
            #expect(entries.keys.allSatisfy { !$0.contains("Search Read Fails") })
        }
    }
#endif
