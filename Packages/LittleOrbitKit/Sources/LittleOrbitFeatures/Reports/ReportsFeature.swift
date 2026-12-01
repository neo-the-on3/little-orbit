import Foundation
import LittleOrbitDomain

/// Everything Reports needs (#27 core), built once by the composition root (the App target) from the injected
/// use case. It makes the spending report's view model for each screen that shows it.
@MainActor
public final class ReportsFeature {
    /// The shared store's change signal, so an open report reloads after any edit, from any window.
    public let updates: LedgerUpdates
    private let spendingReport: any LoadSpendingReportUseCase
    private let netWealthReport: (any LoadNetWealthReportUseCase)?
    private let locale: Locale
    private let timeZone: TimeZone
    private let now: () -> Date

    /// `netWealthReport` defaults to `spendingReport` when that serves net wealth too, as the App's default use case
    /// does, so the composition root needs no new wiring (#184 slice 6).
    public init(
        spendingReport: any LoadSpendingReportUseCase,
        netWealthReport: (any LoadNetWealthReportUseCase)? = nil,
        updates: LedgerUpdates,
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        now: @escaping () -> Date = Date.init,
    ) {
        self.spendingReport = spendingReport
        self.netWealthReport = netWealthReport ?? (spendingReport as? any LoadNetWealthReportUseCase)
        self.updates = updates
        self.locale = locale
        self.timeZone = timeZone
        self.now = now
    }

    public var title: String { ReportText.reportsTitle }
    public var spendingQuestion: String { ReportText.spendingQuestion }
    /// “How is my net wealth changing?”: its row on Reports (#184 slice 6).
    public var netWealthQuestion: String { ReportText.netWealthQuestion }

    public func makeSpendingReport() -> SpendingReportViewModel {
        SpendingReportViewModel(useCase: spendingReport, locale: locale, timeZone: timeZone, now: now)
    }

    /// “How is my net wealth changing?” (#184 slice 6), or `nil` when no use case serves it.
    public func makeNetWealthReport() -> NetWealthReportViewModel? {
        netWealthReport.map { NetWealthReportViewModel(useCase: $0, locale: locale, timeZone: timeZone, now: now) }
    }
}
