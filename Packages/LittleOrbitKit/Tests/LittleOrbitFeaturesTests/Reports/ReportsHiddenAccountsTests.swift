import Foundation
import LittleOrbitDomain
import LittleOrbitFeatures
import LittleOrbitPersistence
import Testing

/// #362: “No Reports Yet” never offers a new-transaction form that can't be saved. The form only lists visible
/// accounts, so with every account hidden it offers Add Account instead. Made-up accounts and amounts only.
@MainActor
@Suite("Reports list: hidden accounts and No Reports Yet (#362)")
struct ReportsHiddenAccountsTests {
    static let zone = TimeZone(identifier: "Asia/Calcutta")!
    static let now = Date(timeIntervalSince1970: 1_793_000_000)

    static func oldWallet(hidden: Bool = true) -> Account {
        Account(
            id: UUID(uuidString: "36200000-0000-0000-0000-000000000001")!,
            name: "Old Wallet",
            type: .cash,
            currencyCode: "INR",
            isHidden: hidden,
            sortOrder: 1,
        )
    }

    static let savings = Account(name: "Everyday Savings", type: .savings, currencyCode: "INR", sortOrder: 0)

    /// The new-transaction form “No Reports Yet” opens: `.new(accountID: nil)`, as on the Accounts home and the Mac.
    static func newTransactionForm(_ repository: InMemoryLedgerRepository) -> TransactionFormViewModel {
        TransactionFormViewModel(
            useCases: TransactionUseCases(repository: repository, categoryNames: CatalogDefaultCategoryNames()),
            mode: .new(accountID: nil),
            locale: Locale(identifier: "en_IN"),
            timeZone: zone,
            now: { now },
        )
    }

    static func start(_ repository: InMemoryLedgerRepository) -> ReportsStartModel {
        ReportsStartModel(useCase: DefaultLoadSpendingReportUseCase(source: repository, defaultCurrency: "INR"))
    }

    @Test("Given only the hidden Old Wallet, When I open Reports, Then No Reports Yet offers Add Account")
    func onlyHiddenAccount() async throws {
        let repository = InMemoryLedgerRepository()
        try repository.saveAccount(Self.oldWallet())
        let model = Self.start(repository)
        await model.load(at: 0)
        let state = try #require(model.emptyState)
        #expect(state.title == "No Reports Yet")
        #expect(state.message == "Reports fill in as you add transactions.")
        #expect(state.action == .addAccount)
        #expect(state.actionTitle == "Add Account")
    }

    @Test("Why: with every account hidden, the new-transaction form has no account to pick")
    func formHasNoAccountWhenAllHidden() throws {
        let repository = InMemoryLedgerRepository()
        try repository.saveAccount(Self.oldWallet())
        let form = Self.newTransactionForm(repository)
        #expect(form.accountOptions.isEmpty)
        #expect(form.accountID == nil)
    }

    @Test("When I unhide Old Wallet and come back, Then the button is Add Transaction And the form opens on Old Wallet")
    func unhideOldWallet() async throws {
        let repository = InMemoryLedgerRepository()
        try repository.saveAccount(Self.oldWallet())
        let model = Self.start(repository)
        await model.load(at: 0)
        #expect(model.emptyState?.action == .addAccount)
        try repository.saveAccount(Self.oldWallet(hidden: false))
        await model.load()
        #expect(model.emptyState?.action == .addTransaction)
        #expect(model.emptyState?.actionTitle == "Add Transaction")
        let form = Self.newTransactionForm(repository)
        #expect(form.accountID == Self.oldWallet().id)
        #expect(form.accountName == "Old Wallet")
    }

    @Test("Given Everyday Savings and the hidden Old Wallet, Add Transaction opens on Everyday Savings, as in #360")
    func visibleBesideHidden() async throws {
        let repository = InMemoryLedgerRepository()
        try repository.saveAccount(Self.savings)
        try repository.saveAccount(Self.oldWallet())
        let model = Self.start(repository)
        await model.load(at: 0)
        #expect(model.emptyState?.action == .addTransaction)
        let form = Self.newTransactionForm(repository)
        #expect(form.accountID == Self.savings.id)
        #expect(form.accountName == "Everyday Savings")
        #expect(form.accountOptions.map(\.name) == ["Everyday Savings"])
    }
}
