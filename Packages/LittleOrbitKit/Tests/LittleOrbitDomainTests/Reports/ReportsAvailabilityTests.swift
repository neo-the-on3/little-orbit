import Foundation
import LittleOrbitDomain
import Testing

/// Whether Reports has anything to show yet (#184 check 19, D420.2). Made-up accounts and amounts only.
@Suite("Reports start: No Reports Yet (#184 check 19)")
struct ReportsAvailabilityTests {
    static let savings = Account(name: "Everyday Savings", type: .savings, currencyCode: "INR")
    static let wallet = Account(name: "Old Wallet", type: .cash, currencyCode: "INR", isHidden: true)
    static let deletedCard = Account(name: "Rewards Card", type: .creditCard, currencyCode: "INR", deletedAt: Date())

    static func expense(_ account: Account, deleted: Bool = false) -> Transaction {
        Transaction(
            type: .expense,
            amount: 250,
            timeZoneID: "Asia/Calcutta",
            accountID: account.id,
            deletedAt: deleted ? Date() : nil,
        )
    }

    @Test("Given a fresh install with no accounts, Reports asks for an account")
    func freshInstall() {
        #expect(ReportsAvailability(snapshot: LedgerSnapshot()) == .noAccounts)
    }

    @Test("Given only a deleted account, it's still a fresh start")
    func onlyDeletedAccount() {
        #expect(ReportsAvailability(snapshot: LedgerSnapshot(accounts: [Self.deletedCard])) == .noAccounts)
    }

    @Test("Given Everyday Savings and no transactions, Reports asks for a transaction")
    func accountWithoutTransactions() {
        #expect(ReportsAvailability(snapshot: LedgerSnapshot(accounts: [Self.savings])) == .noTransactions)
    }

    @Test("A hidden account is still an account")
    func hiddenAccount() {
        #expect(ReportsAvailability(snapshot: LedgerSnapshot(accounts: [Self.wallet])) == .noTransactions)
    }

    @Test("A deleted transaction, or one in a deleted account, doesn't fill Reports in")
    func deletedTransactions() {
        let snapshot = LedgerSnapshot(
            accounts: [Self.savings, Self.deletedCard],
            transactions: [Self.expense(Self.savings, deleted: true), Self.expense(Self.deletedCard)],
        )
        #expect(ReportsAvailability(snapshot: snapshot) == .noTransactions)
    }

    @Test("Given one transaction, Reports shows its list")
    func oneTransaction() {
        let snapshot = LedgerSnapshot(accounts: [Self.savings], transactions: [Self.expense(Self.savings)])
        #expect(ReportsAvailability(snapshot: snapshot) == .ready)
    }

    @Test("A transfer into a live account counts, even when its other side was deleted")
    func transferIn() {
        let transfer = Transaction(
            type: .transfer,
            amount: 2000,
            timeZoneID: "Asia/Calcutta",
            accountID: Self.deletedCard.id,
            transferAccountID: Self.savings.id,
        )
        let snapshot = LedgerSnapshot(accounts: [Self.savings, Self.deletedCard], transactions: [transfer])
        #expect(ReportsAvailability(snapshot: snapshot) == .ready)
    }

    @Test("A transfer between two live accounts ends the empty state")
    func transferBetweenAccounts() {
        let fund = Account(name: "Rainy Day Fund", type: .savings, currencyCode: "INR")
        let transfer = Transaction(
            type: .transfer,
            amount: 5000,
            timeZoneID: "Asia/Calcutta",
            accountID: Self.savings.id,
            transferAccountID: fund.id,
        )
        let snapshot = LedgerSnapshot(accounts: [Self.savings, fund], transactions: [transfer])
        #expect(ReportsAvailability(snapshot: snapshot) == .ready)
    }

    @Test("A future-dated transaction ends the empty state (D417.3)")
    func futureDated() {
        var expense = Self.expense(Self.savings)
        expense.date = Date().addingTimeInterval(7 * 24 * 60 * 60)
        let snapshot = LedgerSnapshot(accounts: [Self.savings], transactions: [expense])
        #expect(ReportsAvailability(snapshot: snapshot) == .ready)
    }

    @Test(
        "Given Everyday Savings and only a scheduled Water Bill, Then Add Transaction, And a ₹250.00 expense next week ends it"
    )
    func scheduledItemAlone() {
        let waterBill = ScheduledItem(
            type: .expense,
            amount: 1200,
            accountID: Self.savings.id,
            details: "Water Bill",
            startDay: CalendarDay(year: 2026, month: 12, day: 5),
            repeatRule: .monthly,
            timeZoneID: "Asia/Calcutta",
            createdAt: Date(),
        )
        var snapshot = LedgerSnapshot(accounts: [Self.savings], scheduledItems: [waterBill])
        #expect(ReportsAvailability(snapshot: snapshot) == .noTransactions)
        var expense = Self.expense(Self.savings)
        expense.date = Date().addingTimeInterval(7 * 24 * 60 * 60)
        snapshot.transactions = [expense]
        #expect(ReportsAvailability(snapshot: snapshot) == .ready)
    }
}
