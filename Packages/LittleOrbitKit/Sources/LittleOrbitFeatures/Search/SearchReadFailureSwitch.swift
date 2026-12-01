#if DEBUG
    import Foundation
    import LittleOrbitDomain
    import Observation

    /// DEBUG builds only (follow-up to #28, #187 check 7, D454): a switch that makes search's store read fail, so
    /// Tester can show “Couldn’t Load Transactions” with Try Again on screen, then turn it off and press Try Again.
    /// It isn't compiled into release builds. The App wraps search's use case in it, the seam the view models already
    /// read through, so nothing else changes; the store is never touched while it's on.
    ///
    /// `-LittleOrbitSearchReadFails YES` starts the app with the read failing; `NO` starts it reading as usual.
    /// Either way the search screen shows the switch, so it can be turned on or off there. Without the argument the
    /// app reads as usual and shows no switch.
    @MainActor
    @Observable
    public final class SearchReadFailureSwitch: SearchTransactionsUseCase {
        public static let argument = "-LittleOrbitSearchReadFails"
        /// The switch's label on the search screen: fixed English, not a catalog entry, like the Debug menu's titles.
        public static let title = "Debug: Search Read Fails"

        /// While on, every read throws `Failure`.
        public var isOn: Bool
        /// How many reads were asked for, failed ones included.
        public private(set) var reads = 0
        @ObservationIgnored private let wrapped: any SearchTransactionsUseCase

        /// The error a read throws while the switch is on.
        public struct Failure: Error {}

        public init(_ wrapped: any SearchTransactionsUseCase, isOn: Bool = false) {
            self.wrapped = wrapped
            self.isOn = isOn
        }

        public func read() throws -> TransactionSearchSnapshot {
            reads += 1
            if isOn {
                throw Failure()
            }
            return try wrapped.read()
        }

        /// The switch's starting state from `arguments`: `true` for YES (or true or 1, as the argument domain reads
        /// them), `false` for any other value, and `nil` when the argument or its value is missing.
        public static func startsOn(in arguments: [String]) -> Bool? {
            guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else {
                return nil
            }
            return ["yes", "true", "1"].contains(arguments[index + 1].lowercased())
        }

        /// `search`, wrapped in the switch when `arguments` name it, else unchanged.
        public static func applying(
            to search: any SearchTransactionsUseCase,
            arguments: [String],
        ) -> any SearchTransactionsUseCase {
            startsOn(in: arguments).map { SearchReadFailureSwitch(search, isOn: $0) } ?? search
        }
    }
#endif
