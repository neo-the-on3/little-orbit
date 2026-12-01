import Foundation

/// Whether Reports has anything to show yet (#184 check 19, D420.2). A fresh install has no accounts; once there's
/// one, Reports waits for the first transaction; after that it lists the reports. The empty state only offers a
/// new transaction when the form has an account to put it in, so not while every account is hidden (#362).
public enum ReportsAvailability: Equatable, Sendable {
    /// No transaction, and no account the new-transaction form can pick: none at all, deleted ones aside, or only
    /// hidden ones (#362). The empty state offers Add Account.
    case noAccounts
    /// No transaction, and at least one visible account: the empty state offers Add Transaction.
    case noTransactions
    /// At least one transaction: Reports lists its reports.
    case ready

    /// Reads `snapshot`. Deleted accounts and deleted transactions don't count. A transaction counts when either of
    /// its accounts (a transfer's other side too) is still there, hidden or not, of any type, future-dated or not:
    /// reports count hidden accounts (D417.1).
    public init(snapshot: LedgerSnapshot) {
        let live = snapshot.accountsVisible()
        let accounts = Set(live.map(\.id))
        let hasTransaction = snapshot.transactions.contains { transaction in
            transaction.deletedAt == nil
                && [transaction.accountID, transaction.transferAccountID]
                    .contains { id in
                        id.map(accounts.contains) ?? false
                    }
        }
        if hasTransaction {
            self = .ready
        } else {
            // The new-transaction form lists only accounts that aren't hidden (`TransactionFormViewModel`).
            self = live.contains { !$0.isHidden } ? .noTransactions : .noAccounts
        }
    }
}
