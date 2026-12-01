import Foundation
import LittleOrbitDomain
import Testing

@testable import LittleOrbitPersistence

/// #357: the write paths the #235 timing suite now gates on, derived from a change by `LedgerWriteTrace`. Runs on
/// every platform; the SwiftData store's own traces are checked in `SwiftDataWriteTimingTests` (macOS).
@Suite("Write path traces for the timing suite (#357)")
struct LedgerWriteTraceTests {
    typealias Trace = LedgerWriteTrace

    static let account = Account(name: "Everyday Savings", type: .savings, currencyCode: "INR")

    static func rows(_ count: Int, payees: [Payee] = []) -> [Transaction] {
        (0..<count)
            .map { index in
                Transaction(
                    amount: Decimal(index + 1),
                    timeZoneID: "UTC",
                    accountID: account.id,
                    payeeID: payees.isEmpty ? nil : payees[index % payees.count].id,
                )
            }
    }

    static func ledger(_ transactions: [Transaction], payees: [Payee] = []) -> LedgerSnapshot {
        LedgerSnapshot(accounts: [account], transactions: transactions, payees: payees)
    }

    static let small: [Trace.Event] = [.step(.fieldsWritten), .step(.linked), .beforeSave, .saved]

    @Test("One saved row: fields, links, one save, on the small paths")
    func oneRow() {
        let changes = LedgerWriteSet(from: Self.ledger([]), to: Self.ledger(Self.rows(1)))
        #expect(Trace.incremental(changes).events == Self.small)
    }

    @Test("A write that changes nothing saves nothing")
    func nothing() {
        let ledger = Self.ledger(Self.rows(3))
        #expect(Trace.incremental(LedgerWriteSet(from: ledger, to: ledger)).events.isEmpty)
    }

    @Test("From the link threshold, the transactions are linked from their parents")
    func largeLink() {
        let count = LedgerWriteTuning.largeLinkThreshold
        let below = LedgerWriteSet(from: Self.ledger([]), to: Self.ledger(Self.rows(count - 1)))
        #expect(Trace.incremental(below).events == Self.small)
        let atThreshold = LedgerWriteSet(from: Self.ledger([]), to: Self.ledger(Self.rows(count)))
        #expect(
            Trace.incremental(atThreshold).events == [
                .step(.fieldsWritten), .step(.linkedFromParents), .step(.linked), .beforeSave, .saved,
            ]
        )
    }

    @Test("From the delete threshold, deleted records are unlinked first")
    func largeDelete() {
        let count = LedgerWriteTuning.largeDeleteThreshold
        let kept = Self.rows(1)
        let below = Self.rows(count - 2)
        let fewer = LedgerWriteSet(from: Self.ledger(kept + below), to: Self.ledger(kept))
        #expect(fewer.deletedCount == count - 2)
        #expect(Trace.incremental(fewer).events == Self.small)
        let payees = (0..<2).map { Payee(name: "Kiosk \($0)") }
        let gone = Self.rows(count - 1, payees: payees)
        let more = LedgerWriteSet(from: Self.ledger(kept + gone, payees: payees), to: Self.ledger(kept))
        #expect(more.deletedCount == count + 1)
        #expect(
            Trace.incremental(more).events == [
                .step(.fieldsWritten), .step(.linked), .step(.unlinked), .beforeSave, .saved,
            ]
        )
    }

    @Test("An action that was one incremental write has no problems")
    func matchingAction() {
        let before = Self.ledger([])
        let after = Self.ledger(Self.rows(150))
        let trace = Trace.incremental(LedgerWriteSet(from: before, to: after))
        #expect(Trace.problems("import", from: before, to: after, trace: trace, writes: 1).isEmpty)
    }

    @Test("A whole-store write, a second write or a different path is a problem")
    func mismatchedActions() {
        let before = Self.ledger([])
        let after = Self.ledger(Self.rows(150))
        let expected = Trace.incremental(LedgerWriteSet(from: before, to: after))
        // The whole-store path calls `beforeSave` and moves the write counter twice.
        let wholeStore = Trace(events: [.beforeSave])
        let problems = Trace.problems("import", from: before, to: after, trace: wholeStore, writes: 2)
        #expect(problems.count == 2)
        #expect(problems.allSatisfy { $0.hasPrefix("import: ") })
        // Linked from each transaction instead of from the parents.
        let perRow = Trace(events: Self.small)
        #expect(Trace.problems("import", from: before, to: after, trace: perRow, writes: 1).count == 1)
        // The same write twice.
        let twice = Trace(events: expected.events + expected.events)
        #expect(Trace.problems("import", from: before, to: after, trace: twice, writes: 2).count == 2)
    }

    @Test("A change only the whole-store write can store is a problem")
    func wholeStoreChange() {
        let before = Self.ledger([])
        var dangling = Self.rows(1)[0]
        dangling.accountID = UUID()
        let after = Self.ledger([dangling])
        let changes = LedgerWriteSet(from: before, to: after)
        #expect(changes.wholeStoreReason == .danglingReference)
        let problems = Trace.problems("save", from: before, to: after, trace: Trace(events: [.beforeSave]), writes: 2)
        #expect(problems.contains { $0.contains("whole-store") })
    }

    @Test("The trace reads as its events")
    func description() {
        #expect(Trace().description == "nothing")
        #expect(Trace(events: Self.small).description == "fieldsWritten, linked, beforeSave, saved")
    }
}
