import Foundation
import LittleOrbitDomain

@testable import LittleOrbitPersistence

/// #357: what one SwiftData write did, in order, as the repository's test hooks report it (`afterStep`,
/// `beforeSave`, `afterSave`), and what it has to do for a given change. The #235 timing suite gates on this
/// instead of on wall-clock bounds. The slow writes those bounds caught were each a different path through the
/// write: main's whole-store write (65–76 s for #270's Bulk Edit), #265's one-by-one delete for Undo Import, and
/// linking each transaction from itself on a large write. The path a write takes is the same on any machine at any
/// load, so checking it can't flake on a busy runner. Plain values, so it runs and is tested on every platform.
struct LedgerWriteTrace: Equatable, CustomStringConvertible {
    enum Event: Equatable, CustomStringConvertible {
        /// `afterStep`: an incremental write reached this step.
        case step(LedgerWriteStep)
        /// `beforeSave`: both paths call it just before their `save()`.
        case beforeSave
        /// `afterSave`: only the incremental write calls it, right after its `save()`.
        case saved

        var description: String {
            switch self {
            case .step(let step): "\(step)"
            case .beforeSave: "beforeSave"
            case .saved: "saved"
            }
        }
    }

    var events: [Event] = []

    mutating func record(_ event: Event) {
        events.append(event)
    }

    var description: String {
        events.isEmpty ? "nothing" : events.map(\.description).joined(separator: ", ")
    }

    /// The events of one incremental write of `changes`, on the paths `LedgerWriteTuning` picks: the fields, the
    /// large-write link step when it links from the parents, the links, the unlink step when it unlinks before
    /// deleting, then one `save()`. A write that changes nothing reports nothing. A whole-store write reports
    /// `beforeSave` alone, so it never matches.
    static func incremental(_ changes: LedgerWriteSet) -> LedgerWriteTrace {
        guard !changes.isEmpty else {
            return LedgerWriteTrace()
        }
        var events: [Event] = [.step(.fieldsWritten)]
        if LedgerWriteTuning.linksFromParents(forLinking: changes.transactions.upserted.count) {
            events.append(.step(.linkedFromParents))
        }
        events.append(.step(.linked))
        if LedgerWriteTuning.deletePath(forDeleting: changes.deletedCount) == .unlinkFirst {
            events.append(.step(.unlinked))
        }
        events += [.beforeSave, .saved]
        return LedgerWriteTrace(events: events)
    }

    /// What's wrong with an action that should store `before` → `after` as one incremental write, given what its
    /// writes reported (`trace`) and how far the repository's write counter moved (`writes`; a whole-store write
    /// moves it twice). Empty when the action did exactly that.
    static func problems(
        _ name: String,
        from before: LedgerSnapshot,
        to after: LedgerSnapshot,
        trace: LedgerWriteTrace,
        writes: UInt64,
    ) -> [String] {
        let changes = LedgerWriteSet(from: before, to: after)
        var problems: [String] = []
        if let reason = changes.wholeStoreReason {
            problems.append("\(name): the change needs the whole-store write (\(reason))")
        }
        if writes != 1 {
            problems.append("\(name): the write counter moved \(writes) times, expected once")
        }
        let expected = incremental(changes)
        if trace != expected {
            problems.append("\(name): the write reported [\(trace)], expected [\(expected)]")
        }
        return problems
    }
}
