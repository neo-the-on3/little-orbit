#if canImport(SwiftUI) && (os(iOS) || os(macOS))
    import LittleOrbitDomain
    import SwiftUI

    /// The net wealth report's period controls: Last 6 Months (the default), This Year and Last Year, and ‹ period ›
    /// to step one whole period back or on (⌘← and ⌘→ on macOS), as in the other reports' controls.
    struct NetWealthPeriodControls: View {
        let model: NetWealthReportViewModel

        var body: some View {
            Picker(model.periodLabel, selection: pick) {
                if model.isStepped {
                    Text(model.periodTitle).tag(Pick.stepped)
                }
                ForEach(model.periods) { period in
                    Text(model.periodName(period)).tag(Pick.preset(period))
                }
            }
            .pickerStyle(.menu)
            HStack {
                Button {
                    Task { await model.step(by: -1) }
                } label: {
                    Label(model.previousPeriodLabel, systemImage: "chevron.left")
                }
                .help(model.previousPeriodLabel)
                .keyboardShortcut(.leftArrow, modifiers: .command)
                Spacer()
                Text(model.periodTitle)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button {
                    Task { await model.step(by: 1) }
                } label: {
                    Label(model.nextPeriodLabel, systemImage: "chevron.right")
                }
                .help(model.nextPeriodLabel)
                .keyboardShortcut(.rightArrow, modifiers: .command)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }

        enum Pick: Hashable {
            case preset(NetWealthPeriod)
            /// A preset moved by ‹ or ›: its choice reads the period on screen.
            case stepped
        }

        private var pick: Binding<Pick> {
            Binding(
                get: { model.isStepped ? Pick.stepped : Pick.preset(model.period) },
                set: { pick in
                    guard case .preset(let period) = pick else {
                        return
                    }
                    Task { await model.select(period) }
                },
            )
        }
    }

    /// The net wealth account filter (D420.4): the accounts that count toward net wealth in the shown currency,
    /// hidden ones too, each ticked by default. The last ticked account's row is disabled, so at least one counts.
    struct NetWealthAccountsSheet: View {
        let model: NetWealthReportViewModel
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                List {
                    Section {
                        ForEach(model.accounts) { option in
                            Toggle(isOn: included(option)) {
                                VStack(alignment: .leading) {
                                    Text(option.account.name)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if option.account.isHidden {
                                        Text(model.hiddenAccountNote)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .disabled(option.isIncluded && !model.canUntick(option.id))
                        }
                    } header: {
                        Text(model.currencyCode)
                    } footer: {
                        Text(model.accountsFooter)
                    }
                }
                .navigationTitle(model.accountsTitle)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) { dismiss() }
                    }
                }
            }
            #if os(macOS)
                .frame(minWidth: 320, minHeight: 280)
            #endif
        }

        private func included(_ option: ReportAccountOption) -> Binding<Bool> {
            Binding(
                get: { option.isIncluded },
                set: { included in Task { await model.setAccount(option.id, included: included) } },
            )
        }
    }
#endif
