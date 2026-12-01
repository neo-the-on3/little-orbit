import Foundation
import LittleOrbitDomain

/// The title of an over-time report's range, from the system formatters: “October 2026” for a month, “2026” for a
/// year, “May – Oct 2026” for any other run of whole months, and “15 Sep – 14 Oct 2026” otherwise.
struct ReportRangeTitle {
    let locale: Locale
    let timeZone: TimeZone

    func title(of range: ReportDayRange) -> String {
        let text = TransactionText(locale: locale)
        switch range.shape {
        case .month:
            return text.format(range.start, template: "MMMMyyyy")
        case .year:
            return text.format(range.start, template: "yyyy")
        case .quarter, .days:
            let lastDay = ReportDayRange.month(year: range.end.year, month: range.end.month).end
            return interval(range, days: range.start.day != 1 || range.end != lastDay)
        }
    }

    /// The system's interval format, as DateIntervalFormatter's MMMyyyy (or dMMMyyyy) template gives it.
    private func interval(_ range: ReportDayRange, days: Bool) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        var style = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
        if days {
            style = style.day()
        }
        style = style.month(.abbreviated).year()
        guard let start = TransactionCalendar.noon(on: range.start, timeZoneID: timeZone.identifier),
            let end = TransactionCalendar.noon(on: range.end, timeZoneID: timeZone.identifier)
        else {
            return "\(range.start.year)"
        }
        return style.format(start..<max(start, end))
    }
}
