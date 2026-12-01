#if canImport(SwiftData) && os(macOS)
    import Foundation
    import LittleOrbitDomain
    import Testing

    @testable import LittleOrbitPersistence

    /// #285, D398: Tester2's N5 Bulk Edit (3,334 of 10,000, 6434969976) through the use cases on a real store file,
    /// reopened as at launch: the rows checked with every rule off the main actor, then one write each for Apply,
    /// Undo and Redo. Since #357 it gates on each being one incremental write on `LedgerWriteTuning`'s paths, and
    /// reports each time against 2.0 s x `TimingScale` (`TimingScale.report`).
    extension SwiftDataWriteTimingTests {
        @Test("A Bulk Edit of 3,334 of 10,000 rows through the use cases, undone and redone, each within 2.0 s (D398)")
        func bulkEditUseCase() throws {
            let folder = try Self.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let seeding = try LittleOrbitStore.makeRepository(configuration: Self.configuration(in: folder))
            try seeding.replaceLedger(with: BulkEditUseCaseTiming.ledger())
            let repository = try LittleOrbitStore.makeRepository(configuration: Self.configuration(in: folder))
            #expect(try repository.transactions().count == BulkEditUseCaseTiming.existing)
            let phases = WritePhases(on: repository)
            defer { phases.stop() }
            var before = try repository.load()
            var problems: [String] = []
            let timing = try BulkEditUseCaseTiming.run(on: repository) { name in
                problems += try phases.problems("bulk edit use case: \(name)", from: before)
                before = try repository.load()
                phases.begin()
            }
            print(
                "SwiftData timing: bulk edit use case of \(timing.selected) in \(BulkEditUseCaseTiming.existing): "
                    + "apply \(timing.apply), undo \(timing.undo), redo \(timing.redo)"
            )
            #expect(timing.selected == BulkEditUseCaseTiming.selected)
            #expect(timing.details[0] == ["Bulk edit"])
            #expect(timing.details[2] == ["Bulk edit"])
            #expect(problems.isEmpty, "\(problems)")
            let bound = BulkEditUseCaseTiming.bound
            try TimingScale.report("bulk edit use case: apply", timing.apply, under: bound)
            try TimingScale.report("bulk edit use case: undo", timing.undo, under: bound)
            try TimingScale.report("bulk edit use case: redo", timing.redo, under: bound)
        }
    }
#endif
