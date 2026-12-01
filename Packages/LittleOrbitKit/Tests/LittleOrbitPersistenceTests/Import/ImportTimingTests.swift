import Foundation
import LittleOrbitPersistence
import Synchronization
import Testing

@testable import LittleOrbitDomain

/// #30 S35: a 5,000-row import stays responsive. Commit and Undo Import run on the main actor, so they save
/// and remove the batch in one pass instead of once per row. Made-up rows.
///
/// #366: the tests gate on that work, not on wall-clock time, so a busy runner can't fail them. Commit and Undo
/// are checked by the writes they make to the store, and the preview by how many names it keys. The times are
/// still printed against their bounds through `TimingScale.report`, which only warns unless
/// `LITTLE_ORBIT_TIMING_GATE=1`.
@Suite("Import commit and Undo timing (#30 S35)")
@MainActor
struct ImportTimingTests {
    static let zone = TimeZone(identifier: "Asia/Kolkata") ?? .gmt
    static let rows = 5000
    static let bound: Duration = .seconds(2)

    /// `count` made-up rows in `year` over 200 payees, with lakh-grouped incomes and quoted notes.
    static func csv(_ count: Int, year: Int) -> String {
        var text = "Date,Amount,Account,Payee,Description,Notes\r\n"
        for index in 0..<count {
            let month = index % 12 + 1
            let day = index % 28 + 1
            let amount = index.isMultiple(of: 7) ? "1,2\(index % 10)0.50" : "-\(index % 900 + 10).25"
            text += "\(year)-\(month < 10 ? "0" : "")\(month)-\(day < 10 ? "0" : "")\(day),"
            text += "\"\(amount)\",Everyday Savings,Kiosk \(index % 200),Row \(index),\"Note, \(index)\"\r\n"
        }
        return text
    }

    static func repository(existing: Int) throws -> InMemoryLedgerRepository {
        let repository = InMemoryLedgerRepository()
        let account = Account(name: "Everyday Savings", type: .savings, currencyCode: "INR", sortOrder: 1)
        var transactions: [Transaction] = []
        transactions.reserveCapacity(existing)
        for index in 0..<existing {
            transactions.append(
                Transaction(
                    type: index.isMultiple(of: 5) ? .income : .expense,
                    amount: Decimal(index % 700 + 1),
                    date: Date(timeIntervalSince1970: 1_700_000_000 + Double(index) * 3600),
                    timeZoneID: zone.identifier,
                    accountID: account.id,
                    details: "Existing \(index)",
                )
            )
        }
        try repository.replaceLedger(with: LedgerSnapshot(accounts: [account], transactions: transactions))
        return repository
    }

    static func preview(_ repository: InMemoryLedgerRepository) throws -> (ImportPreview, any ImportLedgerUseCase) {
        let useCases = ImportUseCases(repository: repository)
        let file = try useCases.pipeline.open(Data(csv(rows, year: 2026).utf8))
        let settings = ImportReadSettings(
            mapping: file.suggestedMapping,
            dateOrder: .yearMonthDay,
            decimalSeparator: .period,
            timeZone: zone,
        )
        let preview = useCases.pipeline.preview(
            rows: useCases.pipeline.rows(in: file, settings: settings),
            ledger: try useCases.ledger.ledger(),
            choices: ImportChoices(),
            settings: settings,
            defaultCurrency: "INR",
        )
        return (preview, useCases.ledger)
    }

    /// One import and its Undo: how long each took, and how many writes each made. The in-memory store's
    /// `revision` moves once per write, so its movement counts them.
    struct Run {
        let existing: Int
        let receipt: ImportReceipt
        let commit: Duration
        let undo: Duration
        let commitWrites: UInt64
        let undoWrites: UInt64
    }

    static func run(existing: Int) throws -> Run {
        let repository = try repository(existing: existing)
        let (preview, ledger) = try preview(repository)
        #expect(preview.failedCount == 0)
        let clock = ContinuousClock()
        var receipt: ImportReceipt?
        let start = try #require(repository.revision)
        let commit = try clock.measure {
            receipt = try ledger.commit(preview, selection: preview.defaultSelection, fileName: "timing.csv")
        }
        let committed = try #require(repository.revision)
        let imported = try #require(receipt)
        #expect(imported.importedCount == rows)
        #expect(try repository.transactions().count == existing + rows)
        let undo = try clock.measure { try ledger.undo(imported) }
        let undone = try #require(repository.revision)
        #expect(try repository.transactions().count == existing)
        print("Import timing: \(rows) rows into \(existing) existing: commit \(commit), undo \(undo)")
        return Run(
            existing: existing,
            receipt: imported,
            commit: commit,
            undo: undo,
            commitWrites: committed - start,
            undoWrites: undone - committed,
        )
    }

    /// #366: what the 2 s bounds caught was an import saved or removed one row at a time (#30 S35), or Undo
    /// checking and deleting its payees one by one (#250). So the gate is the writes: Commit saves each record
    /// it creates, then all its rows in one write; Undo deletes the rows in one write and the created payees in
    /// one more, then each created category and account. Row by row would be 5,000 writes or more, at any speed.
    static func check(_ run: Run, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let receipt = run.receipt
        // The file's 200 payees are new; its one account isn't, and it has no categories.
        #expect(receipt.createdPayees.count == 200, sourceLocation: sourceLocation)
        let records = receipt.createdAccounts.count + receipt.createdCategories.count + receipt.createdPayees.count
        #expect(
            run.commitWrites == UInt64(records + 1),
            "Commit: one write per created record and one for its \(rows) rows",
            sourceLocation: sourceLocation,
        )
        let payeeWrites = receipt.createdPayees.isEmpty ? 0 : 1
        #expect(
            run.undoWrites == UInt64(1 + payeeWrites + receipt.createdCategories.count + receipt.createdAccounts.count),
            "Undo: one write for the rows, one for the payees, one per created category and account",
            sourceLocation: sourceLocation,
        )
        let name = "import of \(rows) rows into \(run.existing)"
        try TimingScale.report("\(name): commit", run.commit, under: bound, sourceLocation: sourceLocation)
        try TimingScale.report("\(name): undo", run.undo, under: bound, sourceLocation: sourceLocation)
    }

    @Test("5,000 rows into an empty ledger: one write for the rows, and Undo removes them in one")
    func intoEmpty() throws {
        try Self.check(try Self.run(existing: 0))
    }

    @Test("5,000 rows into a ledger of 10,000: one write for the rows, and Undo removes them in one")
    func intoTenThousand() throws {
        try Self.check(try Self.run(existing: 10_000))
    }

    /// Counts the names `ImportText.nameKey` keys while `body` runs on this task (#366).
    final class KeyedNames: Sendable {
        private let count = Mutex(0)

        var value: Int { count.withLock { $0 } }

        func measure<T>(_ body: () throws -> T) rethrows -> T {
            try ImportText.$nameKeyProbe.withValue({ self.count.withLock { $0 += 1 } }, operation: body)
        }
    }

    /// Tech Architect NB1 on #190: the preview looks names up in an index made once per plan, so it no longer
    /// grows with rows × existing names. 5,000 rows, each with its own payee, against 10,000 transactions,
    /// 10,000 payees, 600 categories and 40 accounts, all made up. The same rows are planned against an empty
    /// ledger too: with the index, the existing names add little (before it, 123 s against 1.1 s in Debug).
    ///
    /// #366: the gate is the names keyed. Against the ledger, the plan keys each of its live records once more
    /// than alone, for the index, and nothing per row × record. A scan per row would key 50 million more.
    @Test("Preview of 5,000 rows keys each of 10,640 existing names once, not once per row")
    func previewScalesWithNames() throws {
        let accounts = (0..<40)
            .map { index in
                Account(name: "Wallet \(index)", type: .savings, currencyCode: "INR", sortOrder: Double(index))
            }
        let parents = (0..<300)
            .map { index in
                TransactionCategory(name: "Shop \(index)", kind: .expense, sortOrder: Double(index))
            }
        let children = parents.map { parent in
            TransactionCategory(name: "Corner", kind: .expense, parentID: parent.id)
        }
        let payees = (0..<10_000).map { Payee(name: "Kiosk \($0)") }
        let transactions = (0..<10_000)
            .map { index in
                Transaction(
                    type: .expense,
                    amount: Decimal(index % 700 + 1),
                    date: Date(timeIntervalSince1970: 1_700_000_000 + Double(index) * 3600),
                    timeZoneID: Self.zone.identifier,
                    accountID: accounts[index % accounts.count].id,
                    payeeID: payees[index].id,
                    details: "Existing \(index)",
                )
            }
        let ledger = TransactionLedger(
            accounts: accounts,
            transactions: transactions,
            categories: parents + children,
            payees: payees,
        )
        var text = "Date,Amount,Account,Category,Payee,Description\r\n"
        for index in 0..<Self.rows {
            let day = index % 28 + 1
            text += "2026-10-\(day < 10 ? "0" : "")\(day),-\(index % 900 + 10).25,Wallet \(index % 40),"
            text += "Shop \(index % 300) › Corner,Kiosk \(index * 4),Row \(index)\r\n"
        }
        let pipeline = DefaultImportPipeline()
        let file = try pipeline.open(Data(text.utf8))
        let settings = ImportReadSettings(
            mapping: file.suggestedMapping,
            dateOrder: .yearMonthDay,
            decimalSeparator: .period,
            timeZone: Self.zone,
        )
        let rows = pipeline.rows(in: file, settings: settings)
        let clock = ContinuousClock()
        let keyedAlone = KeyedNames()
        let keyedAgainst = KeyedNames()
        let alone = keyedAlone.measure {
            clock.measure {
                _ = pipeline.preview(
                    rows: rows,
                    ledger: TransactionLedger(),
                    choices: ImportChoices(),
                    settings: settings,
                    defaultCurrency: "INR",
                )
            }
        }
        var preview: ImportPreview?
        let elapsed = keyedAgainst.measure {
            clock.measure {
                preview = pipeline.preview(
                    rows: rows,
                    ledger: ledger,
                    choices: ImportChoices(),
                    settings: settings,
                    defaultCurrency: "INR",
                )
            }
        }
        let planned = try #require(preview)
        print("Import timing: preview of \(Self.rows) rows: \(alone) alone, \(elapsed) against 10,000 names")
        let records = ledger.accounts.count + ledger.categories.count + ledger.payees.count
        print("Import names keyed: \(keyedAlone.value) alone, \(keyedAgainst.value) against \(records) records")
        #expect(keyedAlone.value > 0)
        #expect(
            keyedAgainst.value - keyedAlone.value == records,
            "The ledger's names are keyed once each, for the index, not once per row",
        )
        try TimingScale.report(
            "import preview of \(Self.rows) rows against 10,000 names (alone x 2 + 0.5 s)",
            elapsed,
            under: alone * 2 + .milliseconds(500),
        )
        #expect(planned.failedCount == 0)
        #expect(planned.matches.filter { $0.key.kind == .payee && $0.choice != .new }.count == 2500)
        #expect(planned.matches.filter { $0.key.kind == .account && $0.choice != .new }.count == 40)
    }
}
