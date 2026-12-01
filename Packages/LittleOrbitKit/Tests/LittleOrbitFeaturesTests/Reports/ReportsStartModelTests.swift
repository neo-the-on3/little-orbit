import Foundation
import LittleOrbitDomain
import LittleOrbitFeatures
import LittleOrbitPersistence
import Testing

/// A fake ledger for the Reports list's start check, so the model is tested against the use-case protocol only.
@MainActor
final class FakeReportsStartUseCase: LoadSpendingReportUseCase {
    var snapshot = LedgerSnapshot()
    var fails = false
    private(set) var startReads = 0

    struct Failure: Error {}

    func spendingReport(_ query: SpendingReportQuery) async throws -> SpendingReport {
        SpendingReportBuilder.report(in: snapshot, query: query, defaultCurrency: "INR")
    }

    func spendingEntries(_ query: SpendingReportQuery, categoryID: UUID?) async throws -> [SpendingReportEntry] {
        []
    }

    func reportsAvailability() async throws -> ReportsAvailability {
        startReads += 1
        if fails {
            throw Failure()
        }
        return ReportsAvailability(snapshot: snapshot)
    }
}

/// What the empty state's buttons ran, in order.
@MainActor
private final class OpenedActions {
    var list: [ReportsStartAction] = []
}

/// #184 check 19 (D420.2): Given a fresh install with no accounts, When I open Reports, Then “No Reports Yet” /
/// “Reports fill in as you add transactions.” shows with Add Account, And after I add Everyday Savings and come
/// back, the button is Add Transaction. Made-up data only.
@MainActor
@Suite("Reports list: No Reports Yet (#184 check 19)")
struct ReportsStartModelTests {
    static let savings = Account(name: "Everyday Savings", type: .savings, currencyCode: "INR")

    static func expense() -> Transaction {
        Transaction(type: .expense, amount: 300, timeZoneID: "Asia/Calcutta", accountID: savings.id)
    }

    @Test("Given a fresh install, When I open Reports, Then No Reports Yet shows with Add Account")
    func freshInstall() async throws {
        let model = ReportsStartModel(useCase: FakeReportsStartUseCase())
        #expect(model.isLoading)
        #expect(model.emptyState == nil)
        await model.load()
        #expect(!model.isLoading)
        let state = try #require(model.emptyState)
        #expect(state.title == "No Reports Yet")
        #expect(state.message == "Reports fill in as you add transactions.")
        #expect(state.action == .addAccount)
        #expect(state.actionTitle == "Add Account")
        #expect(!model.showsReports)
    }

    @Test("And after I add Everyday Savings and come back, the button is Add Transaction")
    func afterAddingAnAccount() async {
        let useCase = FakeReportsStartUseCase()
        let model = ReportsStartModel(useCase: useCase)
        await model.load(at: 0)
        useCase.snapshot.accounts = [Self.savings]
        await model.load(at: 1)
        #expect(model.emptyState?.title == "No Reports Yet")
        #expect(model.emptyState?.message == "Reports fill in as you add transactions.")
        #expect(model.emptyState?.action == .addTransaction)
        #expect(model.emptyState?.actionTitle == "Add Transaction")
    }

    @Test("Coming back to Reports reads the ledger again, so the button follows an account added elsewhere")
    func comingBackReadsAgain() async {
        let useCase = FakeReportsStartUseCase()
        let model = ReportsStartModel(useCase: useCase)
        await model.load()
        useCase.snapshot.accounts = [Self.savings]
        await model.load()
        #expect(model.emptyState?.action == .addTransaction)
        #expect(useCase.startReads == 2)
    }

    @Test("A store change already read isn't read twice")
    func sameRevisionOnce() async {
        let useCase = FakeReportsStartUseCase()
        let model = ReportsStartModel(useCase: useCase)
        await model.load(at: 3)
        await model.load(at: 3)
        #expect(useCase.startReads == 1)
    }

    @Test("Once there's a transaction, the empty state goes and the reports list shows")
    func firstTransaction() async {
        let useCase = FakeReportsStartUseCase()
        useCase.snapshot = LedgerSnapshot(accounts: [Self.savings])
        let model = ReportsStartModel(useCase: useCase)
        await model.load(at: 0)
        #expect(model.emptyState?.action == .addTransaction)
        useCase.snapshot.transactions = [Self.expense()]
        await model.load(at: 1)
        #expect(model.emptyState == nil)
        #expect(model.showsReports)
    }

    @Test("If the ledger can't be read, the reports list shows, with each report's own Try Again")
    func readFails() async {
        let useCase = FakeReportsStartUseCase()
        useCase.fails = true
        let model = ReportsStartModel(useCase: useCase)
        await model.load()
        #expect(model.emptyState == nil)
        #expect(model.showsReports)
        #expect(!model.isLoading)
    }

    @Test("Deleting the last transaction while Reports is open brings No Reports Yet back")
    func deleteLastTransactionLive() async {
        let useCase = FakeReportsStartUseCase()
        let expense = Self.expense()
        useCase.snapshot = LedgerSnapshot(accounts: [Self.savings], transactions: [expense])
        let model = ReportsStartModel(useCase: useCase)
        await model.load(at: 0)
        #expect(model.showsReports)
        useCase.snapshot.transactions[0].deletedAt = Date()
        await model.load(at: 1)
        #expect(model.emptyState?.title == "No Reports Yet")
        #expect(model.emptyState?.action == .addTransaction)
        #expect(!model.showsReports)
    }

    @Test("Deleting the last transaction elsewhere shows No Reports Yet when Reports opens again")
    func deleteLastTransactionReopen() async {
        let useCase = FakeReportsStartUseCase()
        useCase.snapshot = LedgerSnapshot(accounts: [Self.savings], transactions: [Self.expense()])
        let model = ReportsStartModel(useCase: useCase)
        await model.load()
        #expect(model.showsReports)
        useCase.snapshot.transactions[0].deletedAt = Date()
        await model.load()
        #expect(model.emptyState?.action == .addTransaction)
    }

    @Test("A failed check after No Reports Yet shows the list, never a stale empty state")
    func readFailsAfterEmptyState() async {
        let useCase = FakeReportsStartUseCase()
        let model = ReportsStartModel(useCase: useCase)
        await model.load(at: 0)
        #expect(model.emptyState?.action == .addAccount)
        useCase.fails = true
        await model.load(at: 1)
        #expect(model.emptyState == nil)
        #expect(model.showsReports)
        await model.load()
        #expect(model.emptyState == nil)
        #expect(model.showsReports)
    }

    @Test("Wired to the real use case over the in-memory store, it follows saved accounts and transactions")
    func realUseCase() async throws {
        let repository = InMemoryLedgerRepository()
        let model = ReportsStartModel(useCase: DefaultLoadSpendingReportUseCase(source: repository))
        await model.load(at: 0)
        #expect(model.emptyState?.action == .addAccount)
        try repository.saveAccount(Self.savings)
        await model.load(at: 1)
        #expect(model.emptyState?.action == .addTransaction)
        let expense = Self.expense()
        try repository.saveTransaction(expense)
        await model.load(at: 2)
        #expect(model.emptyState == nil)
        try repository.deleteTransaction(id: expense.id)
        await model.load(at: 3)
        #expect(model.emptyState?.action == .addTransaction)
    }

    @Test("The Reports feature makes the start model over its own use case")
    func feature() async {
        let feature = ReportsFeature(spendingReport: FakeReportsStartUseCase(), updates: LedgerUpdates())
        let model = feature.makeStart()
        await model.load()
        #expect(model.emptyState?.action == .addAccount)
    }

    @Test("Each button runs its own action: Add Account opens the account form, Add Transaction the entry sheet")
    func actions() {
        let opened = OpenedActions()
        let actions = ReportsStartActions(
            addAccount: { opened.list.append(.addAccount) },
            addTransaction: { opened.list.append(.addTransaction) },
        )
        actions.perform(.addAccount)
        actions.perform(.addTransaction)
        #expect(opened.list == [.addAccount, .addTransaction])
    }

    @Test("Its wording is in the String Catalog, the buttons under their own keys")
    func catalog() throws {
        let entries = try StringCatalogTests.entries()
        for key in ["No Reports Yet", "Reports fill in as you add transactions."] {
            #expect(entries[key] == [key], "\(key) is one entry with its English value")
        }
        #expect(entries["report.empty.addAccount"] == ["Add Account"])
        #expect(entries["report.empty.addTransaction"] == ["Add Transaction"])
    }
}
