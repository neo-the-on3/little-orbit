import Foundation
import LittleOrbitDomain

/// The wording of “How is my net wealth changing?” (#184 slice 6), from UI Designer's spec. D420.3 approved the
/// captions, “No change since ‹month›” and “Last 6 Months”; UI Designer approved the row's “No change from
/// ‹month›” and the accounts footer on #361. Copy isn't a gate.
extension ReportText {
    static var netWealthQuestion: String {
        FeatureText.string(
            "How is my net wealth changing?",
            comment: "The net wealth report’s title, a plain question: its row on Reports and its heading.",
        )
    }

    static var netWealthTitle: String {
        FeatureText.string("Net Wealth", comment: "Navigation title of the net wealth over time report.")
    }

    static var lastSixMonths: String {
        FeatureText.string(
            "Last 6 Months",
            comment: "Over-time report period preset: this calendar month and the five before it.",
        )
    }

    /// “Net wealth at the end of October 2026 · INR”, under the end-of-range total.
    static func netWealthCaption(month: String, currencyCode: String) -> String {
        FeatureText.format("Net wealth at the end of %1$@ · %2$@", month, currencyCode)
    }

    /// “Up ₹88,251.50 since May 2026”, “Down ₹… since May 2026” or “No change since May 2026”: the last month end
    /// against the first. `amount` is unsigned.
    static func netWealthChange(_ change: Decimal, amount: String, since month: String) -> String {
        if change > 0 {
            return FeatureText.format("Up %1$@ since %2$@", amount, month)
        }
        if change < 0 {
            return FeatureText.format("Down %1$@ since %2$@", amount, month)
        }
        return FeatureText.format("No change since %@", month)
    }

    /// “+₹1,000.00 from Sep 2026”, or “No change from Sep 2026”: a month's change from the month before. `amount` is
    /// signed.
    static func netWealthMonthChange(_ change: Decimal, amount: String, from month: String) -> String {
        guard change != 0 else {
            return FeatureText.format("No change from %@", month)
        }
        return FeatureText.format("%1$@ from %2$@", amount, month)
    }

    static var netWealthSeries: String {
        FeatureText.string(
            "Net wealth",
            comment: "Net wealth report: the chart’s one series, as the Audio Graph names it.",
        )
    }

    static var netWealthMonthColumn: String {
        FeatureText.string(
            key: "report.column.month",
            defaultValue: "Month",
            comment: "Over-time reports: the Mac table’s month column, and the audio graph’s month axis.",
        )
    }

    static var netWealthColumn: String {
        FeatureText.string(
            key: "report.netWealth.column",
            defaultValue: "Net Wealth",
            comment: "Net wealth report: the Mac table’s column of month-end net wealth.",
        )
    }

    static var netWealthChangeColumn: String {
        FeatureText.string(
            "Change",
            comment: "Net wealth report: the Mac table’s column of each month’s change from the month before.",
        )
    }

    static var netWealthEmptyTitle: String {
        FeatureText.string(
            "No Net Wealth to Show",
            comment: "Net wealth report empty state title: no account in the shown currency counts toward net wealth.",
        )
    }

    static var netWealthEmptyMessage: String {
        FeatureText.string(
            "Accounts you include in net wealth will appear here.",
            comment: "Net wealth report empty state message, under “No Net Wealth to Show”.",
        )
    }

    /// “Only INR accounts that count toward net wealth are listed.”: the account list's footer, in the shown
    /// currency (UI Designer's sign-off on #361).
    static func netWealthAccountsFooter(currencyCode: String) -> String {
        FeatureText.format("Only %@ accounts that count toward net wealth are listed.", currencyCode)
    }
}
