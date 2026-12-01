import Foundation

/// What “How is my net wealth changing?” reads (#184 slice 6): its months, its currency and its accounts.
public struct NetWealthReportQuery: Hashable, Sendable {
    /// Both end days included. There's one point per calendar month in it.
    public var range: ReportDayRange
    /// The currency to show; `nil`, or one no counting account uses, opens on D420.4's currency.
    public var currencyCode: String?
    public var accounts: ReportAccountFilter

    public init(range: ReportDayRange, currencyCode: String? = nil, accounts: ReportAccountFilter = .all) {
        self.range = range
        self.currencyCode = currencyCode
        self.accounts = accounts
    }
}

/// Net wealth at one month's end, in the report's one currency.
public struct NetWealthPoint: Equatable, Sendable {
    /// The month, cut to the report's range.
    public var month: ReportDayRange
    /// The sum of the counted balances at the end of `day`.
    public var amount: Decimal
    /// `amount` less the point before it (for the first point, the balance the day before the range starts).
    public var change: Decimal

    /// The day the balances are taken: the month's last day, or the range's last day if it ends mid-month.
    public var day: CalendarDay { month.end }

    public init(month: ReportDayRange, amount: Decimal, change: Decimal) {
        self.month = month
        self.amount = amount
        self.change = change
    }
}

/// “How is my net wealth changing?” (#184 slice 6): month-end net wealth in one currency at a time, never mixed.
public struct NetWealthReport: Equatable, Sendable {
    public var range: ReportDayRange
    /// The currency shown, or `nil` when no account counts toward net wealth.
    public var currencyCode: String?
    /// Every currency a counting account uses, the default currency first, then by code.
    public var currencies: [String]
    /// Oldest first, one per month in the range. Empty when no account counts.
    public var points: [NetWealthPoint]
    /// The net wealth the day before the range starts.
    public var previousAmount: Decimal
    /// The account filter's list: the accounts that count toward net wealth in the shown currency (D420.4).
    public var accounts: [ReportAccountOption]

    public init(
        range: ReportDayRange,
        currencyCode: String?,
        currencies: [String],
        points: [NetWealthPoint],
        previousAmount: Decimal,
        accounts: [ReportAccountOption],
    ) {
        self.range = range
        self.currencyCode = currencyCode
        self.currencies = currencies
        self.points = points
        self.previousAmount = previousAmount
        self.accounts = accounts
    }

    /// The last point less the first: “Up ₹88,251.50 since May 2026”. `nil` with no points.
    public var change: Decimal? {
        guard let first = points.first, let last = points.last else {
            return nil
        }
        return last.amount - first.amount
    }
}

/// Builds the net wealth report from the ledger.
///
/// What counts (D22, D417.1, D420.4): every account in the shown currency, hidden ones too, unless “Exclude from
/// net wealth” is on, and only while it's ticked in the filter. A balance is the account's balance as D21 defines
/// it, taken at the end of a day instead of today: its opening balance plus every transaction on or before that
/// day, on its own calendar day in its own time zone. So a future-dated transaction counts at its month's end
/// (D319.2). Credit balances are negative.
public enum NetWealthReportBuilder {
    public static func report(
        in snapshot: LedgerSnapshot,
        query: NetWealthReportQuery,
        defaultCurrency: String,
    ) -> NetWealthReport {
        let range =
            query.range.start <= query.range.end
            ? query.range : ReportDayRange(start: query.range.end, end: query.range.start)
        let counting = snapshot.accountsVisible().filter(\.includeInNetWorth)
        let (currencies, currency) = pickCurrency(
            counting: counting,
            requested: query.currencyCode,
            defaultCurrency: defaultCurrency,
        )
        guard let currency else {
            return NetWealthReport(
                range: range,
                currencyCode: nil,
                currencies: [],
                points: [],
                previousAmount: 0,
                accounts: [],
            )
        }
        let listed = counting.filter { CurrencyCode.normalize($0.currencyCode) == currency }
            .sorted { lhs, rhs in
                let order = lhs.name.localizedStandardCompare(rhs.name)
                return order == .orderedSame ? lhs.id.uuidString < rhs.id.uuidString : order == .orderedAscending
            }
        let counted = listed.filter { query.accounts.includes($0.id) }
        let changes = dailyChanges(in: snapshot, accounts: Set(counted.map(\.id)))
        var running = counted.reduce(Decimal(0)) { $0 + $1.openingBalance }
        var next = changes.startIndex
        // Days only move forward, so each change is added once.
        func balance(atEndOf day: CalendarDay) -> Decimal {
            while next < changes.endIndex, changes[next].day <= day {
                running += changes[next].amount
                next += 1
            }
            return running
        }
        let previous = balance(atEndOf: dayBefore(range.start))
        var last = previous
        let points = months(in: range)
            .map { month in
                let amount = balance(atEndOf: month.end)
                defer { last = amount }
                return NetWealthPoint(month: month, amount: amount, change: amount - last)
            }
        return NetWealthReport(
            range: range,
            currencyCode: currency,
            currencies: currencies,
            points: points,
            previousAmount: previous,
            accounts: listed.map { ReportAccountOption(account: $0, isIncluded: query.accounts.includes($0.id)) },
        )
    }

    /// D420.4: the requested currency if a counting account uses it; else the default currency if one does; else
    /// the currency of the most counting accounts, ties going alphabetically. `nil` when nothing counts.
    static func pickCurrency(
        counting: [Account],
        requested: String?,
        defaultCurrency: String,
    ) -> (currencies: [String], currency: String?) {
        let defaultCode = CurrencyCode.normalize(defaultCurrency)
        var counts: [String: Int] = [:]
        for account in counting {
            counts[CurrencyCode.normalize(account.currencyCode), default: 0] += 1
        }
        let currencies = counts.keys.sorted { lhs, rhs in
            if lhs == defaultCode || rhs == defaultCode {
                return lhs == defaultCode && rhs != defaultCode
            }
            return lhs < rhs
        }
        if let requested = requested.map(CurrencyCode.normalize), counts[requested] != nil {
            return (currencies, requested)
        }
        if counts[defaultCode] != nil {
            return (currencies, defaultCode)
        }
        let most = counts.sorted { lhs, rhs in
            lhs.value != rhs.value ? lhs.value > rhs.value : lhs.key < rhs.key
        }
        return (currencies, most.first?.key)
    }

    /// Each live transaction's effect on the counted accounts, by its own calendar day, oldest first.
    private static func dailyChanges(
        in snapshot: LedgerSnapshot,
        accounts: Set<UUID>,
    ) -> [(day: CalendarDay, amount: Decimal)] {
        var result: [(day: CalendarDay, amount: Decimal)] = []
        for transaction in snapshot.transactions where transaction.deletedAt == nil {
            let touched = [transaction.accountID, transaction.transferAccountID].compactMap(\.self)
                .filter(accounts.contains)
            guard !touched.isEmpty else {
                continue
            }
            let amount = Set(touched).reduce(Decimal(0)) { $0 + LedgerBook.effect(of: transaction, on: $1) }
            result.append(
                (TransactionCalendar.ownDay(of: transaction.date, timeZoneID: transaction.timeZoneID), amount)
            )
        }
        return result.sorted { $0.day < $1.day }
    }

    /// The calendar months `range` touches, each cut to the range.
    private static func months(in range: ReportDayRange) -> [ReportDayRange] {
        var months: [ReportDayRange] = []
        var month = ReportDayRange.month(year: range.start.year, month: range.start.month)
        while month.start <= range.end {
            months.append(ReportDayRange(start: max(month.start, range.start), end: min(month.end, range.end)))
            month = month.stepped(by: 1)
        }
        return months
    }

    private static func dayBefore(_ day: CalendarDay) -> CalendarDay {
        if day.day > 1 {
            return CalendarDay(year: day.year, month: day.month, day: day.day - 1)
        }
        let previous = ReportDayRange.month(year: day.year, month: day.month).stepped(by: -1)
        return previous.end
    }
}
