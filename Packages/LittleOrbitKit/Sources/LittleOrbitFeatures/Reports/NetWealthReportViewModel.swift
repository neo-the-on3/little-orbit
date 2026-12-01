import Foundation
import LittleOrbitDomain
import Observation

/// One month end of the net wealth report, ready for the chart, the rows, the Mac table and VoiceOver.
public struct NetWealthPointModel: Identifiable, Equatable, Sendable {
    /// The day the balances are taken.
    public var id: CalendarDay
    /// “Oct 2026”, for the rows, the table and the chart's axis.
    public var monthTitle: String
    /// “October 2026”: the point's VoiceOver label.
    public var spokenMonth: String
    /// For the chart. The text fields carry the exact amount.
    public var amount: Double
    public var amountText: String
    public var amountTone: AmountTone
    /// “+₹1,000.00 from Sep 2026”, or “No change from Sep 2026”.
    public var changeText: String
    /// “₹9,000.00, −₹3,200.00 from Sep 2026”: the point's VoiceOver value.
    public var accessibilityValue: String
}

/// “How is my net wealth changing?” (#184 slice 6) for iOS and macOS: month-end net wealth in one currency at a
/// time (D17), counting the accounts D22 and D420.4 name. It depends only on `LoadNetWealthReportUseCase`, and every
/// read is async, so the report is built off the main actor.
@MainActor
@Observable
public final class NetWealthReportViewModel {
    public private(set) var selection: NetWealthSelection = .default
    /// The accounts counted: every account that counts toward net wealth, hidden ones too, until some are unticked.
    public private(set) var accountFilter: ReportAccountFilter = .all

    /// Oldest first, for the chart and the Mac table.
    public private(set) var points: [NetWealthPointModel] = []
    public private(set) var totalText = ""
    public private(set) var totalCaption = ""
    /// “Up ₹88,251.50 since May 2026”.
    public private(set) var changeText = ""
    public private(set) var periodTitle = ""
    public private(set) var currencies: [String] = []
    public private(set) var currencyCode = ""
    /// The accounts that count toward net wealth in the shown currency (D420.4).
    public private(set) var accounts: [ReportAccountOption] = []
    public private(set) var loadFailed = false
    /// True until the first load.
    public private(set) var isLoading = true
    /// Goes up on every load.
    public private(set) var revision = 0

    @ObservationIgnored private var storeRevision: Int?
    @ObservationIgnored private var requestedCurrency: String?
    /// Counts loads, so only the latest one started is shown when two overlap.
    @ObservationIgnored private var loadCount = 0
    @ObservationIgnored private let useCase: any LoadNetWealthReportUseCase
    @ObservationIgnored let locale: Locale
    @ObservationIgnored private let formatter: MoneyFormatter
    @ObservationIgnored private let text: TransactionText
    @ObservationIgnored private let timeZone: TimeZone
    @ObservationIgnored private let now: () -> Date

    public init(
        useCase: any LoadNetWealthReportUseCase,
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        now: @escaping () -> Date = Date.init,
    ) {
        self.useCase = useCase
        self.locale = locale
        self.formatter = MoneyFormatter(locale: locale)
        self.text = TransactionText(locale: locale)
        self.timeZone = timeZone
        self.now = now
    }

    public var title: String { ReportText.netWealthQuestion }
    public var navigationTitle: String { ReportText.netWealthTitle }
    public var seriesName: String { ReportText.netWealthSeries }
    public var monthColumn: String { ReportText.netWealthMonthColumn }
    public var netWealthColumn: String { ReportText.netWealthColumn }
    public var changeColumn: String { ReportText.netWealthChangeColumn }
    public var periodLabel: String { ReportText.period }
    public var currencyLabel: String { ReportText.currency }
    public var emptyTitle: String { ReportText.netWealthEmptyTitle }
    public var emptyMessage: String { ReportText.netWealthEmptyMessage }
    public var loadFailedTitle: String { ReportText.loadFailedTitle }
    public var loadFailedMessage: String { ReportText.tryAgain }
    public var tryAgainButton: String { ReportText.tryAgainButton }
    public var previousPeriodLabel: String { ReportText.previousPeriod }
    public var nextPeriodLabel: String { ReportText.nextPeriod }

    /// What VoiceOver reads for the chart, and the audio graph's summary: the caption, then the change.
    public var chartSummary: String { [totalCaption, changeText].joined(separator: ", ") }

    /// Newest first, for the iOS rows.
    public var rows: [NetWealthPointModel] { points.reversed() }

    /// A negative point gets a rule at 0 (UI Designer's spec).
    public var showsZeroLine: Bool { points.contains { $0.amount < 0 } }

    /// The picker shows with 2 or more counting currencies.
    public var showsCurrencyPicker: Bool { currencies.count > 1 }

    /// No account counts toward net wealth: “No Net Wealth to Show”.
    public var isEmpty: Bool { !isLoading && !loadFailed && accounts.isEmpty }

    // MARK: - Period

    public var period: NetWealthPeriod { selection.period }
    public var periods: [NetWealthPeriod] { NetWealthPeriod.allCases }
    /// ‹ or › moved the preset, so the menu shows the stepped period's title as its own choice.
    public var isStepped: Bool { selection.isStepped }

    public func periodName(_ period: NetWealthPeriod) -> String {
        switch period {
        case .lastSixMonths: ReportText.lastSixMonths
        case .thisYear: ReportText.periodName(.thisYear)
        case .lastYear: ReportText.periodName(.lastYear)
        }
    }

    /// Shows `period` from today, then reloads.
    public func select(_ period: NetWealthPeriod) async {
        let selection = NetWealthSelection(period: period)
        guard selection != self.selection else {
            return
        }
        self.selection = selection
        await load()
    }

    /// One whole period back (‹, −1) or on (›, +1): six months, or a year.
    public func step(by steps: Int) async {
        selection = selection.stepped(by: steps)
        await load()
    }

    // MARK: - Currency and accounts

    /// Shows `code` and keeps it while the period changes. A new currency ticks every account again, since the list
    /// shows only that currency's accounts.
    public func selectCurrency(_ code: String) async {
        if code != currencyCode {
            accountFilter = .all
        }
        requestedCurrency = code
        await load()
    }

    public var accountsTitle: String { ReportText.accountsTitle }
    public var hiddenAccountNote: String { ReportText.hiddenAccount }
    public var accountsValue: String {
        ReportText.accountsValue(accounts.filter(\.isIncluded).count, total: accounts.count)
    }
    public var accountsFooter: String { ReportText.netWealthAccountsFooter(currencyCode: currencyCode) }

    /// The last ticked account can't be unticked, so at least one always counts.
    public func canUntick(_ accountID: UUID) -> Bool {
        accounts.contains { $0.id != accountID && accountFilter.includes($0.id) }
    }

    /// Ticks or unticks an account, then reloads. Unticking the last ticked account does nothing.
    public func setAccount(_ accountID: UUID, included: Bool) async {
        if !included, !canUntick(accountID) {
            return
        }
        var filter = accountFilter
        filter.set(included, for: accountID)
        guard filter != accountFilter else {
            return
        }
        accountFilter = filter
        await load()
    }

    // MARK: - Loading

    /// Reads the report again. A load that's overtaken by a newer one, or cancelled, changes nothing.
    public func load() async {
        loadCount += 1
        let current = loadCount
        let range = selection.range(today: TransactionTiming.today(now(), timeZone: timeZone))
        let query = NetWealthReportQuery(range: range, currencyCode: requestedCurrency, accounts: accountFilter)
        do {
            let report = try await useCase.netWealthReport(query)
            guard current == loadCount else {
                return
            }
            loadFailed = false
            apply(report)
        } catch is CancellationError {
            return
        } catch {
            guard current == loadCount else {
                return
            }
            loadFailed = true
            points = []
            totalText = ""
            totalCaption = ""
            changeText = ""
            currencies = []
            accounts = []
            periodTitle = ReportRangeTitle(locale: locale, timeZone: timeZone).title(of: range)
        }
        isLoading = false
        revision += 1
    }

    /// Loads again after a change to the shared store at `storeRevision`, unless that change has been read.
    public func load(at storeRevision: Int) async {
        guard storeRevision != self.storeRevision else {
            return
        }
        self.storeRevision = storeRevision
        await load()
    }

    /// Try Again after a failed read (D318.5).
    public func retry() async {
        await load()
    }

    private func apply(_ report: NetWealthReport) {
        periodTitle = ReportRangeTitle(locale: locale, timeZone: timeZone).title(of: report.range)
        currencies = report.currencies
        accounts = report.accounts
        guard let code = report.currencyCode, let first = report.points.first, let last = report.points.last else {
            currencyCode = report.currencyCode ?? ""
            points = []
            totalText = ""
            totalCaption = ""
            changeText = ""
            return
        }
        currencyCode = code
        var previousMonth = text.format(dayBefore(first.month.start), template: "MMMyyyy")
        points = report.points.map { point in
            let monthTitle = text.format(point.day, template: "MMMyyyy")
            defer { previousMonth = monthTitle }
            let amountText = formatter.string(point.amount, currencyCode: code)
            let changeText = ReportText.netWealthMonthChange(
                point.change,
                amount: formatter.string(point.change, currencyCode: code, showsPlus: true),
                from: previousMonth,
            )
            return NetWealthPointModel(
                id: point.day,
                monthTitle: monthTitle,
                spokenMonth: text.format(point.day, template: "MMMMyyyy"),
                amount: NSDecimalNumber(decimal: point.amount).doubleValue,
                amountText: amountText,
                amountTone: point.amount < 0 ? .negative : .neutral,
                changeText: changeText,
                accessibilityValue: [amountText, changeText].joined(separator: ", "),
            )
        }
        totalText = formatter.string(last.amount, currencyCode: code)
        totalCaption = ReportText.netWealthCaption(
            month: text.format(last.day, template: "MMMMyyyy"),
            currencyCode: code,
        )
        let change = report.change ?? 0
        changeText = ReportText.netWealthChange(
            change,
            amount: formatter.string(change.magnitude, currencyCode: code),
            since: text.format(first.day, template: "MMMMyyyy"),
        )
    }

    private func dayBefore(_ day: CalendarDay) -> CalendarDay {
        TransactionText.adding(-1, to: day)
    }
}
