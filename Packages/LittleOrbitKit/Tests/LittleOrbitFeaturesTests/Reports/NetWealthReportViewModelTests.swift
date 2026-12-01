import Foundation
import LittleOrbitDomain
import LittleOrbitFeatures
import LittleOrbitPersistence
import Testing

/// A fake net wealth source over a fixed snapshot, so the view model is tested against the use-case protocol only.
@MainActor
final class FakeNetWealthReportUseCase: LoadNetWealthReportUseCase {
    var snapshot: LedgerSnapshot
    var defaultCurrency = "USD"
    var fails = false
    private(set) var requests: [NetWealthReportQuery] = []

    init(snapshot: LedgerSnapshot) {
        self.snapshot = snapshot
    }

    struct Failure: Error {}

    func netWealthReport(_ query: NetWealthReportQuery) async throws -> NetWealthReport {
        requests.append(query)
        if fails {
            throw Failure()
        }
        return NetWealthReportBuilder.report(in: snapshot, query: query, defaultCurrency: defaultCurrency)
    }
}

/// Made-up accounts as the consolidated criteria name them (comment 6738964162, check 18 as corrected in
/// 7297866694), in Asia/Calcutta; today is 25 Oct 2026.
@MainActor
enum NetWealthViewFixture {
    static let zone = "Asia/Calcutta"
    static let locale = Locale(identifier: "en_IN")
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

    static func date(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    static func transaction(_ type: TransactionType, _ amount: Decimal, _ account: Account, _ month: Int, _ day: Int)
        -> Transaction
    {
        Transaction(type: type, amount: amount, date: date(month, day), timeZoneID: zone, accountID: account.id)
    }

    static var transactions: [Transaction] {
        [
            transaction(.income, 1_000, savings, 6, 15),
            transaction(.expense, 300, savings, 7, 31),
            transaction(.expense, 500, oldWallet, 8, 1),
            transaction(.income, 5_000, loanTracker, 9, 4),
            transaction(.expense, 100, euroCard, 9, 10),
            transaction(.expense, 3_200, savings, 10, 28),
        ]
    }

    static func snapshot(
        _ accounts: [Account] = [savings, rewardsCard, oldWallet, loanTracker, euroCard],
        transactions: [Transaction] = transactions,
    ) -> LedgerSnapshot {
        LedgerSnapshot(accounts: accounts, transactions: transactions)
    }

    static func model(_ useCase: any LoadNetWealthReportUseCase) -> NetWealthReportViewModel {
        NetWealthReportViewModel(
            useCase: useCase,
            locale: locale,
            timeZone: TimeZone(identifier: zone)!,
            now: { date(10, 25) },
        )
    }
}

@MainActor
@Suite("Net wealth report view model (#184 slice 6)")
struct NetWealthReportViewModelTests {
    typealias N = NetWealthViewFixture  // swiftlint:disable:this type_name

    @Test("Last 6 Months by default: the end-of-range total, its caption, and the change since the first month")
    func header() async {
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot()))
        #expect(model.isLoading)
        await model.load()
        #expect(!model.isLoading)
        #expect(model.period == .lastSixMonths)
        #expect(SpendingReportFiltersTests.plain(model.periodTitle) == "May – Oct 2026")
        #expect(model.currencyCode == "INR")
        #expect(model.totalText == "₹9,000.00")
        #expect(model.totalCaption == "Net wealth at the end of October 2026 · INR")
        #expect(model.changeText == "Down ₹3,000.00 since May 2026")
        #expect(!model.isEmpty)
        #expect(model.title == "How is my net wealth changing?")
    }

    @Test("One point per month end, oldest first, each the INR sum only, with its change")
    func points() async {
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot()))
        await model.load()
        #expect(
            model.points.map(\.monthTitle) == ["May 2026", "Jun 2026", "Jul 2026", "Aug 2026", "Sep 2026", "Oct 2026"]
        )
        #expect(model.points.map(\.amount) == [12_000, 13_000, 12_700, 12_200, 12_200, 9_000])
        #expect(
            model.points.map(\.amountText) == [
                "₹12,000.00", "₹13,000.00", "₹12,700.00", "₹12,200.00", "₹12,200.00", "₹9,000.00",
            ]
        )
        #expect(
            model.points.map(\.changeText) == [
                "No change from Apr 2026", "+₹1,000.00 from May 2026", "−₹300.00 from Jun 2026",
                "−₹500.00 from Jul 2026", "No change from Aug 2026", "−₹3,200.00 from Sep 2026",
            ]
        )
        // iOS rows are newest first.
        #expect(model.rows.map(\.monthTitle).first == "Oct 2026")
        #expect(!model.showsZeroLine)
    }

    @Test("VoiceOver: each point's label is its month and its value the amount; one Net wealth series")
    func accessibility() async {
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot()))
        await model.load()
        let last = model.points.last
        #expect(last?.spokenMonth == "October 2026")
        #expect(last?.accessibilityValue == "₹9,000.00, −₹3,200.00 from Sep 2026")
        #expect(model.seriesName == "Net wealth")
    }

    @Test("Check 18: it opens on INR with USD as the default; the filter lists the 3 counting INR accounts, ticked")
    func filter() async {
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot()))
        await model.load()
        #expect(model.currencyCode == "INR")
        #expect(model.accounts.map(\.account.name) == ["Everyday Savings", "Old Wallet", "Rewards Card"])
        #expect(model.accounts.map(\.isIncluded) == [true, true, true])
        #expect(model.accountsFooter == "Only INR accounts that count toward net wealth are listed.")
        #expect(model.accountsValue == "All")
        #expect(model.showsCurrencyPicker)
        #expect(model.currencies == ["EUR", "INR"])
    }

    @Test("Unticking Old Wallet reloads without it; the last ticked account can't be unticked")
    func untick() async {
        let fake = FakeNetWealthReportUseCase(snapshot: N.snapshot())
        let model = N.model(fake)
        await model.load()
        await model.setAccount(N.oldWallet.id, included: false)
        #expect(model.totalText == "₹7,500.00")
        #expect(model.accountsValue == "2 of 3")
        await model.setAccount(N.rewardsCard.id, included: false)
        #expect(model.accountsValue == "1 of 3")
        #expect(!model.canUntick(N.savings.id))
        await model.setAccount(N.savings.id, included: false)
        #expect(fake.requests.last?.accounts.includes(N.savings.id) == true)
        await model.setAccount(N.oldWallet.id, included: true)
        #expect(model.totalText == "₹9,000.00")
    }

    @Test("Picking EUR shows only EUR, negative for the card, with a zero line, and ticks every account again")
    func euro() async {
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot()))
        await model.load()
        await model.setAccount(N.oldWallet.id, included: false)
        await model.selectCurrency("EUR")
        #expect(model.currencyCode == "EUR")
        #expect(model.totalText == "−€100.00")
        #expect(model.changeText == "Down €100.00 since May 2026")
        #expect(model.showsZeroLine)
        #expect(model.accounts.map(\.account.name) == ["Euro Card"])
        #expect(model.accountsFooter == "Only EUR accounts that count toward net wealth are listed.")
        await model.selectCurrency("INR")
        #expect(model.accounts.map(\.isIncluded) == [true, true, true])
    }

    @Test("‹ › step by six months and keep the currency; a year preset titles the year")
    func stepping() async {
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot()))
        await model.load()
        await model.selectCurrency("EUR")
        await model.step(by: -1)
        #expect(SpendingReportFiltersTests.plain(model.periodTitle) == "Nov 2025 – Apr 2026")
        #expect(model.isStepped)
        #expect(model.currencyCode == "EUR")
        #expect(model.changeText == "No change since November 2025")
        await model.select(.thisYear)
        #expect(!model.isStepped)
        #expect(model.periodTitle == "2026")
        #expect(model.points.count == 12)
        #expect(model.periods == [.lastSixMonths, .thisYear, .lastYear])
        #expect(model.periodName(.lastSixMonths) == "Last 6 Months")
    }

    @Test("Up, with a plus-free amount, when net wealth grew")
    func up() async {
        let fake = FakeNetWealthReportUseCase(snapshot: N.snapshot())
        fake.snapshot.transactions.append(N.transaction(.income, 5_000, N.savings, 10, 2))
        let model = N.model(fake)
        await model.load()
        #expect(model.changeText == "Up ₹2,000.00 since May 2026")
    }

    @Test("No counting accounts: “No Net Wealth to Show”")
    func empty() async {
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot([N.loanTracker])))
        await model.load()
        #expect(model.isEmpty)
        #expect(model.points.isEmpty)
        #expect(model.emptyTitle == "No Net Wealth to Show")
        #expect(model.emptyMessage == "Accounts you include in net wealth will appear here.")
    }

    @Test("A failed read shows Try Again, and Try Again reloads")
    func retry() async {
        let fake = FakeNetWealthReportUseCase(snapshot: N.snapshot())
        fake.fails = true
        let model = N.model(fake)
        await model.load()
        #expect(model.loadFailed)
        #expect(!model.isEmpty)
        #expect(model.points.isEmpty)
        fake.fails = false
        await model.retry()
        #expect(!model.loadFailed)
        #expect(model.totalText == "₹9,000.00")
    }

    @Test("A store change is read once")
    func storeRevision() async {
        let fake = FakeNetWealthReportUseCase(snapshot: N.snapshot())
        let model = N.model(fake)
        await model.load(at: 3)
        await model.load(at: 3)
        #expect(fake.requests.count == 1)
        await model.load(at: 4)
        #expect(fake.requests.count == 2)
    }

    @Test("Wired to the real use case over the in-memory store, it reads saved balances")
    func realUseCase() async throws {
        let repository = InMemoryLedgerRepository()
        try repository.saveAccount(N.savings)
        try repository.saveTransaction(N.transaction(.expense, 250.50, N.savings, 9, 3))
        let useCase = DefaultLoadSpendingReportUseCase(source: repository, defaultCurrency: "INR")
        let model = N.model(useCase)
        await model.load()
        #expect(model.totalText == "₹9,749.50")
    }

    @Test("The Reports feature offers the net wealth report when its use case serves it")
    func feature() {
        let spending = FakeSpendingReportUseCase(snapshot: LedgerSnapshot(accounts: [], transactions: []))
        let plain = ReportsFeature(spendingReport: spending, updates: LedgerUpdates())
        #expect(plain.makeNetWealthReport() == nil)
        let feature = ReportsFeature(
            spendingReport: spending,
            netWealthReport: FakeNetWealthReportUseCase(snapshot: N.snapshot()),
            updates: LedgerUpdates(),
        )
        #expect(feature.netWealthQuestion == "How is my net wealth changing?")
        #expect(feature.makeNetWealthReport()?.period == .lastSixMonths)
    }

    @Test("Check 17 (gate) on every test account: ₹49,500.00, ₹53,500.00 without Rewards Card, −€120.00 in EUR")
    func checkSeventeen() async {
        let transactions = [
            N.transaction(.income, 42_000, N.savings, 10, 1),
            N.transaction(.expense, 500, N.oldWallet, 8, 1),
            N.transaction(.expense, 4_000, N.rewardsCard, 10, 2),
            N.transaction(.expense, 150_000, N.loanTracker, 9, 4),
            N.transaction(.expense, 120, N.euroCard, 10, 3),
        ]
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot(transactions: transactions)))
        await model.load()
        #expect(model.totalText == "₹49,500.00")
        #expect(model.accounts.map(\.account.name) == ["Everyday Savings", "Old Wallet", "Rewards Card"])
        await model.setAccount(N.rewardsCard.id, included: false)
        #expect(model.totalText == "₹53,500.00")
        await model.selectCurrency("EUR")
        #expect(model.totalText == "−€120.00")
        #expect(model.points.last?.amountTone == .negative)
    }

    @Test("Change lines: Down since the first month; a row reads +… from, or No change from, the month before")
    func changeLines() async {
        // INR month ends: ₹50,000.00 (Apr), ₹51,000.00 (May and Jun), ₹48,000.00 (Oct).
        let savings = Account(name: "Everyday Savings", type: .savings, currencyCode: "INR", openingBalance: 50_000)
        let transactions = [
            N.transaction(.income, 1_000, savings, 5, 10),
            N.transaction(.expense, 3_000, savings, 10, 5),
        ]
        let model = N.model(FakeNetWealthReportUseCase(snapshot: N.snapshot([savings], transactions: transactions)))
        await model.load()
        #expect(model.changeText == "Down ₹3,000.00 since May 2026")
        #expect(model.points.first?.changeText == "+₹1,000.00 from Apr 2026")
        #expect(model.points.dropFirst().first?.changeText == "No change from May 2026")
    }
}
