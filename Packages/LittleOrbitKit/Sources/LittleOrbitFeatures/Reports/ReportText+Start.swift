import Foundation

/// The Reports list's fresh-install empty state (#184 check 19, D420.2).
extension ReportText {
    static var noReportsTitle: String {
        FeatureText.string(
            "No Reports Yet",
            comment:
                "Reports list empty state title on a fresh install, above “Reports fill in as you add transactions.” (D420.2).",
        )
    }

    static var noReportsMessage: String {
        FeatureText.string(
            "Reports fill in as you add transactions.",
            comment: "Reports list empty state message, under “No Reports Yet” (D420.2).",
        )
    }

    static var addAccount: String {
        FeatureText.string(
            key: "report.empty.addAccount",
            defaultValue: "Add Account",
            comment: "Reports list empty state button with no accounts yet: opens the new-account form (D420.2).",
        )
    }

    static var addTransaction: String {
        FeatureText.string(
            key: "report.empty.addTransaction",
            defaultValue: "Add Transaction",
            comment:
                "Reports list empty state button once there’s an account but no transaction: opens the new-transaction sheet (D420.2).",
        )
    }
}
