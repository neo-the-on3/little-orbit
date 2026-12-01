#if canImport(SwiftUI) && (os(iOS) || os(macOS))
    import SwiftUI

    /// “No Reports Yet” / “Reports fill in as you add transactions.” with Add Account, or Add Transaction once
    /// there's an account (#184 check 19, D420.2). SwiftUI's own `ContentUnavailableView`, as on Scheduled, so it
    /// follows Dynamic Type and centres in the space it has on iOS and the Mac.
    struct ReportsEmptyView: View {
        let state: ReportsEmptyState
        /// The host's Add Account and Add Transaction. Without them it shows its title and message only, never a
        /// button that does nothing.
        let actions: ReportsStartActions?

        var body: some View {
            ContentUnavailableView {
                Label {
                    Text(state.title)
                } icon: {
                    Image(systemName: "chart.bar.xaxis")
                }
            } description: {
                Text(state.message)
            } actions: {
                button
            }
            // The chart icon is decorative. Hiding it inside the label doesn't take effect in ContentUnavailableView
            // (as on Payees), so VoiceOver gets the title as a header, the message, then the button.
            .accessibilityRepresentation {
                VStack {
                    Text(state.title)
                        .accessibilityAddTraits(.isHeader)
                    Text(state.message)
                    button
                }
            }
        }

        @ViewBuilder private var button: some View {
            if let actions {
                Button(state.actionTitle) {
                    actions.perform(state.action)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
#endif
