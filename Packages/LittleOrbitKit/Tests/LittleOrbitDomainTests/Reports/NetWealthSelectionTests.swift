import Foundation
import LittleOrbitDomain
import Testing

@Suite("Net wealth periods (#184 slice 6)")
struct NetWealthSelectionTests {
    typealias F = TransactionFixture  // swiftlint:disable:this type_name

    @Test("Last 6 Months is the default: this month and the five before it")
    func lastSixMonths() {
        #expect(NetWealthSelection.default.period == .lastSixMonths)
        #expect(
            NetWealthSelection.default.range(today: F.day(2026, 10, 25))
                == ReportDayRange(start: F.day(2026, 5, 1), end: F.day(2026, 10, 31))
        )
        #expect(
            NetWealthSelection.default.range(today: F.day(2026, 2, 3))
                == ReportDayRange(start: F.day(2025, 9, 1), end: F.day(2026, 2, 28))
        )
    }

    @Test("‹ › step Last 6 Months by six months, and a year by a year")
    func stepping() {
        let today = F.day(2026, 10, 25)
        let back = NetWealthSelection.default.stepped(by: -1)
        #expect(back.range(today: today) == ReportDayRange(start: F.day(2025, 11, 1), end: F.day(2026, 4, 30)))
        #expect(back.stepped(by: 2).range(today: today).start == F.day(2026, 11, 1))
        let year = NetWealthSelection(period: .thisYear)
        #expect(year.range(today: today) == ReportDayRange.year(2026))
        #expect(year.stepped(by: 1).range(today: today) == ReportDayRange.year(2027))
        #expect(NetWealthSelection(period: .lastYear).range(today: today) == ReportDayRange.year(2025))
    }

    @Test("A stepped selection says so, so the menu can show the stepped period's title")
    func isStepped() {
        #expect(!NetWealthSelection.default.isStepped)
        #expect(NetWealthSelection.default.stepped(by: 1).isStepped)
    }
}
