import Foundation
import LittleOrbitDomain
import Testing

@testable import LittleOrbitPersistence

/// #285, D398: the Bulk Edit of 3,334 of 10,000 rows through the use cases on the in-memory store, Linux CI
/// included: Apply, Undo and Redo each within 2.0 s x `TimingScale`. The SwiftData store's run is in
/// `SwiftDataWriteTimingTests+BulkEditUseCase.swift`.
///
/// #366: what that bound caught was a Bulk Edit or its Undo or Redo saving the rows one by one (each save checks
/// the whole ledger again) instead of building the ledger once and writing it in one `writeBatch`. So the gate is
/// the writes: each of Apply, Undo and Redo moves the store's `revision` exactly once, where one by one would move
/// it 3,334 times, at any speed. The times are still printed against the bound through `TimingScale.report`,
/// which only warns unless `LITTLE_ORBIT_TIMING_GATE=1`.
@MainActor
@Suite("Bulk edit use case timing (#285)", .serialized)
struct BulkEditUseCaseTimingTests {
    typealias T = BulkEditUseCaseTiming  // swiftlint:disable:this type_name

    @Test("Apply, Undo and Redo of 3,334 of 10,000 rows are each one write (D398)")
    func inMemory() throws {
        let repository = InMemoryLedgerRepository(now: { Date(timeIntervalSince1970: 1_800_000_000) })
        try repository.replaceLedger(with: T.ledger())
        var writes: [String: UInt64] = [:]
        var last = try #require(repository.revision)
        let timing = try T.run(on: repository) { phase in
            let now = try #require(repository.revision)
            writes[phase] = now - last
            last = now
        }
        print(
            "In-memory timing: bulk edit use case of \(timing.selected) in \(T.existing): "
                + "apply \(timing.apply), undo \(timing.undo), redo \(timing.redo); writes \(writes)"
        )
        #expect(timing.selected == T.selected)
        #expect(timing.details[0] == ["Bulk edit"])
        #expect(!timing.details[1].contains("Bulk edit"))
        #expect(timing.details[1].count == T.selected)
        #expect(timing.details[2] == ["Bulk edit"])
        #expect(writes == ["apply": 1, "undo": 1, "redo": 1], "Each step is one batch write, not one per row")
        try TimingScale.report("bulk edit use case: apply", timing.apply, under: T.bound)
        try TimingScale.report("bulk edit use case: undo", timing.undo, under: T.bound)
        try TimingScale.report("bulk edit use case: redo", timing.redo, under: T.bound)
    }
}
