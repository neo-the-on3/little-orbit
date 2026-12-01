import Foundation
import LittleOrbitDomain
import Testing

/// Made-up accounts for “How is my net wealth changing?” (#184 slice 6), as the consolidated criteria name them
/// (comment 6738964162, check 18 as corrected in 7297866694): Everyday Savings (INR), Rewards Card (INR), a hidden
/// Old Wallet (INR), Loan Tracker (INR, Exclude from net wealth) and Euro Card (EUR). Dates are in Asia/Calcutta;
/// today is 25 Oct 2026.
enum NetWealthFixture {
    typealias F = TransactionFixture  // swiftlint:disable:this type_name

    static let savings = Account(name: "Everyday Savings", type: .savings, currencyCode: "INR", openingBalance: 10_000)
    static let oldWallet = Account(
        name: "Old Wallet",
        type: .cash,
        currencyCode: "INR",
        openingBalance: 2_000,
        isHidden: true,
    )
    static let loanTracker = Account(
        name: "Loan Tracker",
        type: .loan,
        currencyCode: "INR",
        openingBalance: -50_000,
        includeInNetWorth: false,
    )
    static let euroCard = Account(name: "Euro Card", type: .creditCard, currencyCode: "EUR", openingBalance: 0)
    static let rewardsCard = Account(name: "Rewards Card", type: .creditCard, currencyCode: "INR", openingBalance: 0)

    static let today = F.day(2026, 10, 25)
    static let lastSixMonths = ReportDayRange(start: F.day(2026, 5, 1), end: F.day(2026, 10, 31))

    static func expense(_ amount: Decimal, _ account: Account, _ month: Int, _ day: Int) -> Transaction {
        F.expense(amount, on: F.date(2026, month, day), account: account.id)
    }

    static func income(_ amount: Decimal, _ account: Account, _ month: Int, _ day: Int) -> Transaction {
        F.income(amount, on: F.date(2026, month, day), account: account.id)
    }

    /// Month-end activity from May to November 2026.
    static var transactions: [Transaction] {
        var deleted = expense(9_999, savings, 9, 2)
        deleted.deletedAt = F.date(2026, 9, 3)
        return [
            income(1_000, savings, 6, 15),
            // 11:30 pm on 31 Jul in its own time zone: July's balance.
            F.expense(300, on: F.date(2026, 7, 31, 23, 30), account: savings.id),
            expense(500, oldWallet, 8, 1),
            income(5_000, loanTracker, 9, 4),
            expense(100, euroCard, 9, 10),
            // A card payment from INR to EUR: 2,000 INR out, 20 EUR in.
            F.transfer(2_000, on: F.date(2026, 10, 5), from: savings.id, to: euroCard.id, received: 20),
            // Future-dated in October still counts at October's end (D319.2).
            expense(1_200, savings, 10, 28),
            expense(700, savings, 11, 3),
            deleted,
        ]
    }

    static func snapshot(
        _ accounts: [Account] = [savings, rewardsCard, oldWallet, loanTracker, euroCard],
        transactions: [Transaction] = transactions,
    ) -> LedgerSnapshot {
        LedgerSnapshot(accounts: accounts, transactions: transactions)
    }

    static func report(
        _ snapshot: LedgerSnapshot = snapshot(),
        range: ReportDayRange = lastSixMonths,
        currency: String? = nil,
        accounts: ReportAccountFilter = .all,
        defaultCurrency: String = "USD",
    ) -> NetWealthReport {
        NetWealthReportBuilder.report(
            in: snapshot,
            query: NetWealthReportQuery(range: range, currencyCode: currency, accounts: accounts),
            defaultCurrency: defaultCurrency,
        )
    }
}

@Suite("Net wealth report (#184 slice 6)")
struct NetWealthReportTests {
    typealias N = NetWealthFixture  // swiftlint:disable:this type_name
    typealias F = TransactionFixture  // swiftlint:disable:this type_name

    @Test("Each INR point is the sum of the counting INR balances at that month's end; EUR never added")
    func oneCurrencyAtATime() {
        let report = N.report(currency: "INR")
        #expect(report.currencyCode == "INR")
        #expect(
            report.points.map(\.day) == [
                F.day(2026, 5, 31), F.day(2026, 6, 30), F.day(2026, 7, 31),
                F.day(2026, 8, 31), F.day(2026, 9, 30), F.day(2026, 10, 31),
            ]
        )
        // Everyday Savings + Old Wallet. Loan Tracker is excluded; Euro Card's EUR is never added.
        #expect(report.points.map(\.amount) == [12_000, 13_000, 12_700, 12_200, 12_200, 9_000])
        #expect(report.previousAmount == 12_000)
    }

    @Test("EUR is its own series, and a credit balance is negative")
    func euroSeries() {
        let report = N.report(currency: "EUR")
        #expect(report.currencyCode == "EUR")
        #expect(report.points.map(\.amount) == [0, 0, 0, 0, -100, -80])
        #expect(report.accounts.map(\.account.name) == ["Euro Card"])
    }

    @Test("Check 18: with USD as the default it opens on INR; the filter lists the counting INR accounts, ticked")
    func filterAndOpeningCurrency() {
        let report = N.report()
        #expect(report.currencyCode == "INR")
        #expect(report.accounts.map(\.account.name) == ["Everyday Savings", "Old Wallet", "Rewards Card"])
        #expect(report.accounts.map(\.isIncluded) == [true, true, true])
        #expect(report.accounts.map(\.account.isHidden) == [false, true, false])
        #expect(!report.accounts.contains { $0.account.name == "Loan Tracker" || $0.account.name == "Euro Card" })
        #expect(report.currencies == ["EUR", "INR"])
    }

    @Test("D420.4: it opens on the default currency when a counting account uses it")
    func opensOnDefaultCurrency() {
        #expect(N.report(defaultCurrency: "EUR").currencyCode == "EUR")
        #expect(N.report(defaultCurrency: "eur").currencyCode == "EUR")
        #expect(N.report(defaultCurrency: "INR").currencyCode == "INR")
    }

    @Test("D420.4: an excluded account's currency doesn't count toward the opening currency")
    func excludedAccountsDontPickTheCurrency() {
        // Loan Tracker is the only INR account and it's excluded: EUR is the only counting currency.
        let report = N.report(N.snapshot([N.loanTracker, N.euroCard]), defaultCurrency: "INR")
        #expect(report.currencyCode == "EUR")
        #expect(report.currencies == ["EUR"])
    }

    @Test("D420.4: a tie on the most counting accounts goes alphabetically")
    func tieGoesAlphabetically() {
        let report = N.report(N.snapshot([N.savings, N.euroCard]))
        #expect(report.currencyCode == "EUR")
    }

    @Test("A picked currency with no counting account falls back to the opening currency")
    func unknownCurrencyFallsBack() {
        #expect(N.report(currency: "JPY").currencyCode == "INR")
    }

    @Test("D22: unticking hidden Old Wallet lowers every point by its balance, and ticking adds it back")
    func untickingAnAccount() {
        var filter = ReportAccountFilter.all
        filter.set(false, for: N.oldWallet.id)
        let report = N.report(currency: "INR", accounts: filter)
        #expect(report.points.map(\.amount) == [10_000, 11_000, 10_700, 10_700, 10_700, 7_500])
        #expect(report.accounts.map(\.isIncluded) == [true, false, true])
        filter.set(true, for: N.oldWallet.id)
        #expect(N.report(currency: "INR", accounts: filter).points.last?.amount == 9_000)
    }

    @Test("D22: a credit card that isn't excluded counts, with its negative balance")
    func creditCardCounts() {
        let accounts = [N.savings, N.oldWallet, N.loanTracker, N.euroCard, N.rewardsCard]
        let transactions = N.transactions + [N.expense(4_000, N.rewardsCard, 10, 2)]
        let report = N.report(N.snapshot(accounts, transactions: transactions), currency: "INR")
        #expect(report.accounts.map(\.account.name) == ["Everyday Savings", "Old Wallet", "Rewards Card"])
        #expect(report.points.last?.amount == 5_000)
    }

    @Test("A deleted account doesn't count and isn't listed")
    func deletedAccount() {
        var gone = N.oldWallet
        gone.deletedAt = F.date(2026, 9, 1)
        let report = N.report(N.snapshot([N.savings, gone, N.euroCard]), currency: "INR")
        #expect(report.accounts.map(\.account.name) == ["Everyday Savings"])
        #expect(report.points.first?.amount == 10_000)
    }

    @Test("No counting accounts: no currency, no points, no accounts")
    func nothingCounts() {
        let report = N.report(N.snapshot([N.loanTracker]))
        #expect(report.currencyCode == nil)
        #expect(report.points.isEmpty)
        #expect(report.accounts.isEmpty)
        #expect(report.currencies.isEmpty)
    }

    @Test("A range ending mid-month takes its last point on the range's last day")
    func partialLastMonth() {
        let range = ReportDayRange(start: F.day(2026, 9, 15), end: F.day(2026, 10, 27))
        let report = N.report(range: range, currency: "INR")
        #expect(report.points.map(\.day) == [F.day(2026, 9, 30), F.day(2026, 10, 27)])
        // The 28 Oct expense is after the range's last day.
        #expect(report.points.map(\.amount) == [12_200, 10_200])
        #expect(report.previousAmount == 12_200)
    }

    @Test("The change since the first month, and each month's change from the one before")
    func changes() {
        let report = N.report(currency: "INR")
        #expect(report.change == -3_000)
        #expect(report.points.map(\.change) == [0, 1_000, -300, -500, 0, -3_200])
    }

    @Test("A month end agrees with the Accounts screen's net wealth on that day, per currency (D7, D22)")
    func agreesWithAccounts() throws {
        let snapshot = N.snapshot()
        let monthEnd = F.day(2026, 9, 30)
        let totals = try ComputeNetWealth(defaultCurrency: "USD")(
            accounts: snapshot.accounts,
            transactions: snapshot.transactions,
            today: monthEnd,
        )
        let september = ReportDayRange.month(year: 2026, month: 9)
        for total in totals {
            let report = N.report(snapshot, range: september, currency: total.currencyCode)
            #expect(report.points.last?.amount == total.amount, "\(total.currencyCode)")
        }
        #expect(totals.map(\.currencyCode) == ["EUR", "INR"])
    }

    @Test(
        "Check 17 (gate) on every test account: October is ₹49,500.00, ₹53,500.00 without Rewards Card, −€120.00 in EUR"
    )
    func checkSeventeen() {
        // Month-end October 2026: Everyday Savings ₹52,000.00, Old Wallet ₹1,500.00, Rewards Card −₹4,000.00,
        // Loan Tracker −₹2,00,000.00 (excluded) and Euro Card −€120.00.
        let transactions = [
            N.income(42_000, N.savings, 10, 1),
            N.expense(500, N.oldWallet, 8, 1),
            N.expense(4_000, N.rewardsCard, 10, 2),
            N.expense(150_000, N.loanTracker, 9, 4),
            N.expense(120, N.euroCard, 10, 3),
        ]
        let snapshot = N.snapshot(transactions: transactions)
        let inr = N.report(snapshot, currency: "INR")
        #expect(inr.points.last?.amount == 49_500)
        #expect(inr.points.map(\.amount) == [12_000, 12_000, 12_000, 11_500, 11_500, 49_500])
        var filter = ReportAccountFilter.all
        filter.set(false, for: N.rewardsCard.id)
        #expect(N.report(snapshot, currency: "INR", accounts: filter).points.last?.amount == 53_500)
        let eur = N.report(snapshot, currency: "EUR")
        #expect(eur.points.last?.amount == -120)
        #expect(eur.accounts.map(\.account.name) == ["Euro Card"])
    }

    @Test("D146.8: an opening balance counts at month ends before the account's opening date, as the register's does")
    func openingBalanceBeforeOpeningDate() throws {
        let travel = Account(
            name: "Travel Fund",
            type: .savings,
            currencyCode: "INR",
            openingBalance: 20_000,
            openingDate: F.date(2026, 9, 1),
        )
        let snapshot = N.snapshot([travel], transactions: [N.expense(2_500, travel, 8, 10)])
        let report = N.report(snapshot, currency: "INR")
        #expect(report.points.map(\.amount) == [20_000, 20_000, 20_000, 17_500, 17_500, 17_500])
        for point in report.points {
            #expect(try point.amount == AccountBalance.current(of: travel.id, in: snapshot, today: point.day))
        }
    }
}
