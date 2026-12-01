import Foundation

/// Whether Reports has anything to show yet (#184 check 19, D420.2). A fresh install has no accounts; once there's
/// one, Reports waits for the first transaction; after that it lists the reports.
public enum ReportsStart: Equatable, Sendable {
    /// No account, deleted ones aside: the empty state offers Add Account.
    case noAccounts
    /// Accounts, hidden ones included, but no transaction in any of them: the empty state offers Add Transaction.
    case noTransactions
    /// At least one transaction: Reports lists its reports.
    case ready

    /// Reads `snapshot`. Deleted accounts and deleted transactions don't count. A transaction counts when either of
    /// its accounts (a transfer's other side too) is still there, of any type, future-dated or not.
    public init(snapshot: LedgerSnapshot) {
        let accounts = Set(snapshot.accountsVisible().map(\.id))
        guard !accounts.isEmpty else {
            self = .noAccounts
            return
        }
        let hasTransaction = snapshot.transactions.contains { transaction in
            transaction.deletedAt == nil
                && [transaction.accountID, transaction.transferAccountID]
                    .contains { id in
                        id.map(accounts.contains) ?? false
                    }
        }
        self = hasTransaction ? .ready : .noTransactions
    }
}

extension LoadSpendingReportUseCase {
    /// A source that can't tell shows the reports list, as before #184 check 19. The app's source reads its ledger
    /// (`DefaultLoadSpendingReportUseCase`).
    public func reportsStart() async throws -> ReportsStart {
        .ready
    }
}
