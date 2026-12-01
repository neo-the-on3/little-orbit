import Foundation
import LittleOrbitDomain
import Testing

/// Whether Reports has anything to show yet (#184 check 19, D420.2). Made-up accounts and amounts only.
@Suite("Reports start: No Reports Yet (#184 check 19)")
struct ReportsStartTests {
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
        #expect(ReportsStart(snapshot: LedgerSnapshot()) == .noAccounts)
    }

    @Test("Given only a deleted account, it's still a fresh start")
    func onlyDeletedAccount() {
        #expect(ReportsStart(snapshot: LedgerSnapshot(accounts: [Self.deletedCard])) == .noAccounts)
    }

    @Test("Given Everyday Savings and no transactions, Reports asks for a transaction")
    func accountWithoutTransactions() {
        #expect(ReportsStart(snapshot: LedgerSnapshot(accounts: [Self.savings])) == .noTransactions)
    }

    @Test("A hidden account is still an account")
    func hiddenAccount() {
        #expect(ReportsStart(snapshot: LedgerSnapshot(accounts: [Self.wallet])) == .noTransactions)
    }

    @Test("A deleted transaction, or one in a deleted account, doesn't fill Reports in")
    func deletedTransactions() {
        let snapshot = LedgerSnapshot(
            accounts: [Self.savings, Self.deletedCard],
            transactions: [Self.expense(Self.savings, deleted: true), Self.expense(Self.deletedCard)],
        )
        #expect(ReportsStart(snapshot: snapshot) == .noTransactions)
    }

    @Test("Given one transaction, Reports shows its list")
    func oneTransaction() {
        let snapshot = LedgerSnapshot(accounts: [Self.savings], transactions: [Self.expense(Self.savings)])
        #expect(ReportsStart(snapshot: snapshot) == .ready)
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
        #expect(ReportsStart(snapshot: snapshot) == .ready)
    }
}
