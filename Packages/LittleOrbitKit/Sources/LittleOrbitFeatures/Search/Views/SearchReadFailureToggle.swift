#if canImport(SwiftUI) && (os(iOS) || os(macOS)) && DEBUG
    import LittleOrbitTheme
    import SwiftUI

    /// DEBUG builds only: the search screen's bar with `SearchReadFailureSwitch`, shown only when the launch argument
    /// wrapped search in it. A tap turns the read failure on or off; Try Again then reads again (D454). The label is
    /// fixed English (`Text(verbatim:)`), so it never enters the String Catalog.
    struct SearchReadFailureToggle: View {
        @Bindable var failure: SearchReadFailureSwitch

        var body: some View {
            Toggle(isOn: $failure.isOn) {
                Text(verbatim: SearchReadFailureSwitch.title)
            }
            .padding(.horizontal, Spacing.space3)
            .padding(.vertical, Spacing.space2)
            .background(.bar)
            .accessibilityIdentifier("debug.searchReadFails")
        }
    }
#endif
