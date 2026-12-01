import Foundation

/// The net wealth report's presets (#184 slice 6, UI Designer's spec: the over-time reports' presets, Last 6
/// Months first as the default).
public enum NetWealthPeriod: String, CaseIterable, Identifiable, Sendable {
    /// This month and the five before it.
    case lastSixMonths
    case thisYear
    case lastYear

    public var id: String { rawValue }
}

/// What the net wealth report covers: a preset moved back or on by ‹ › some whole periods. Last 6 Months steps by
/// six months, and a year by a year.
public struct NetWealthSelection: Hashable, Sendable {
    public var period: NetWealthPeriod
    public var offset: Int

    public static let `default` = NetWealthSelection(period: .lastSixMonths)

    public init(period: NetWealthPeriod, offset: Int = 0) {
        self.period = period
        self.offset = offset
    }

    /// Whether ‹ › moved it from its preset.
    public var isStepped: Bool { offset != 0 }

    /// The same preset `steps` periods on (back when negative).
    public func stepped(by steps: Int) -> NetWealthSelection {
        NetWealthSelection(period: period, offset: offset + steps)
    }

    /// The whole months covered for `today`.
    public func range(today: CalendarDay) -> ReportDayRange {
        switch period {
        case .lastSixMonths:
            let thisMonth = ReportDayRange.month(year: today.year, month: today.month)
            let lastMonth = thisMonth.stepped(by: offset * 6)
            return ReportDayRange(start: lastMonth.stepped(by: -5).start, end: lastMonth.end)
        case .thisYear:
            return .year(today.year + offset)
        case .lastYear:
            return .year(today.year - 1 + offset)
        }
    }
}
