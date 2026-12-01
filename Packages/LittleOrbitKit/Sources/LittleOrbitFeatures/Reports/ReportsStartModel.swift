import Foundation
import LittleOrbitDomain
import Observation

/// What the Reports empty state's button does (#184 check 19, D420.2).
public enum ReportsStartAction: Equatable, Sendable {
    /// Opens the new-account form.
    case addAccount
    /// Opens the new-transaction sheet.
    case addTransaction
}

/// “No Reports Yet” on a fresh install: its title, message and one button (#184 check 19, D420.2).
public struct ReportsEmptyState: Equatable, Sendable {
    public let action: ReportsStartAction

    public init(action: ReportsStartAction) {
        self.action = action
    }

    /// “No Reports Yet”.
    public var title: String { ReportText.noReportsTitle }
    /// “Reports fill in as you add transactions.”
    public var message: String { ReportText.noReportsMessage }
    /// “Add Account”, then “Add Transaction” once there's an account.
    public var actionTitle: String {
        switch action {
        case .addAccount: ReportText.addAccount
        case .addTransaction: ReportText.addTransaction
        }
    }
}

/// The host screen's Add Account and Add Transaction, for the empty state's button. The iOS Accounts home passes
/// its own account form and entry sheet, so the button opens the same flows as the rest of the app.
public struct ReportsStartActions {
    private let addAccount: @MainActor () -> Void
    private let addTransaction: @MainActor () -> Void

    public init(addAccount: @escaping @MainActor () -> Void, addTransaction: @escaping @MainActor () -> Void) {
        self.addAccount = addAccount
        self.addTransaction = addTransaction
    }

    @MainActor
    public func perform(_ action: ReportsStartAction) {
        switch action {
        case .addAccount: addAccount()
        case .addTransaction: addTransaction()
        }
    }
}

/// Whether the Reports list shows its reports or “No Reports Yet” (#184 check 19). It reads the ledger when Reports
/// opens and after every change to the shared store, so adding an account turns Add Account into Add Transaction,
/// and the first transaction brings the list.
@MainActor
@Observable
public final class ReportsStartModel {
    /// `nil` once there's a transaction, until the first read, or when the ledger can't be read.
    public private(set) var emptyState: ReportsEmptyState?
    /// True until the first read ends, so the list doesn't flash before the empty state.
    public private(set) var isLoading = true

    /// The shared store's revision the last `load(at:)` read, so a change is read once.
    @ObservationIgnored private var storeRevision: Int?
    /// Counts reads, so only the latest one started is shown when two overlap.
    @ObservationIgnored private var loadCount = 0
    @ObservationIgnored private let useCase: any LoadSpendingReportUseCase

    public init(useCase: any LoadSpendingReportUseCase) {
        self.useCase = useCase
    }

    /// The reports list shows: there's a transaction, or the ledger couldn't be read and each report shows its own
    /// failure and Try Again.
    public var showsReports: Bool { !isLoading && emptyState == nil }

    /// Reads the ledger again. A read that's overtaken by a newer one, or cancelled, changes nothing.
    public func load() async {
        loadCount += 1
        let current = loadCount
        let start: ReportsAvailability
        do {
            start = try await useCase.reportsAvailability()
        } catch is CancellationError {
            return
        } catch {
            start = .ready
        }
        guard current == loadCount else {
            return
        }
        emptyState =
            switch start {
            case .noAccounts: ReportsEmptyState(action: .addAccount)
            case .noTransactions: ReportsEmptyState(action: .addTransaction)
            case .ready: nil
            }
        isLoading = false
    }

    /// Reads again after a change to the shared store at `storeRevision`, from any window, unless that change has
    /// already been read.
    public func load(at storeRevision: Int) async {
        guard storeRevision != self.storeRevision else {
            return
        }
        self.storeRevision = storeRevision
        await load()
    }
}
