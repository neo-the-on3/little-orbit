#if canImport(SwiftUI) && (os(iOS) || os(macOS))
    import Accessibility
    import Charts
    import LittleOrbitDomain
    import SwiftUI

    /// “How is my net wealth changing?” (#184 slice 6, UI Designer's spec): the period and currency controls, the
    /// end-of-range net wealth with its caption and change, a line chart of the month ends, then one row a month,
    /// newest first. On the Mac a table, oldest month first, replaces the rows. There's no drill-down in 1.0.
    struct NetWealthReportView: View {
        @State private var model: NetWealthReportViewModel
        @State private var showsAccounts = false
        private let updates: LedgerUpdates

        init(model: NetWealthReportViewModel, updates: LedgerUpdates) {
            _model = State(initialValue: model)
            self.updates = updates
        }

        var body: some View {
            layout
                .navigationTitle(model.navigationTitle)
                .toolbar {
                    ToolbarItem {
                        Button {
                            showsAccounts = true
                        } label: {
                            Label(model.accountsTitle, systemImage: "line.3.horizontal.decrease.circle")
                        }
                        .accessibilityValue(model.accountsValue)
                        .disabled(model.accounts.isEmpty)
                    }
                }
                .sheet(isPresented: $showsAccounts) {
                    NetWealthAccountsSheet(model: model)
                }
                .task { await model.load() }
                // Any edit to the shared store, from any window, regenerates the report.
                .onChange(of: updates.revision) {
                    let revision = updates.revision
                    Task { await model.load(at: revision) }
                }
        }

        @ViewBuilder private var layout: some View {
            #if os(macOS)
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading) {
                        controls
                    }
                    .padding([.horizontal, .top])
                    if model.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if model.loadFailed {
                        failedView
                            .frame(maxHeight: .infinity)
                    } else if model.isEmpty {
                        emptyView
                            .frame(maxHeight: .infinity)
                    } else {
                        header
                            .padding(.horizontal)
                        NetWealthChartView(model: model)
                            .padding(.horizontal)
                        NetWealthTable(model: model)
                    }
                }
            #else
                List {
                    Section {
                        controls
                    }
                    content
                }
            #endif
        }

        @ViewBuilder private var controls: some View {
            Text(model.title)
                .font(.title3)
                .accessibilityAddTraits(.isHeader)
            NetWealthPeriodControls(model: model)
            if model.showsCurrencyPicker {
                Picker(model.currencyLabel, selection: currency) {
                    ForEach(model.currencies, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
                .pickerStyle(.segmented)
            }
        }

        private var header: some View {
            VStack(alignment: .leading) {
                Text(model.totalText)
                    .font(.title.bold())
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(model.totalCaption)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.changeText)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }

        private var emptyView: some View {
            ContentUnavailableView(
                model.emptyTitle,
                systemImage: "chart.line.uptrend.xyaxis",
                description: Text(model.emptyMessage),
            )
        }

        private var failedView: some View {
            ContentUnavailableView {
                Label(model.loadFailedTitle, systemImage: "exclamationmark.triangle")
            } description: {
                Text(model.loadFailedMessage)
            } actions: {
                Button(model.tryAgainButton) {
                    Task { await model.retry() }
                }
            }
        }

        private var currency: Binding<String> {
            Binding(get: { model.currencyCode }, set: { code in Task { await model.selectCurrency(code) } })
        }

        @ViewBuilder private var content: some View {
            if model.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else if model.loadFailed {
                failedView
            } else if model.isEmpty {
                emptyView
            } else {
                Section {
                    header
                }
                Section {
                    NetWealthChartView(model: model)
                }
                Section {
                    ForEach(model.rows) { row in
                        NetWealthRowView(row: row)
                    }
                }
            }
        }
    }

    /// The month ends as a line with a point each, in one currency. A negative point adds a rule at 0. VoiceOver
    /// reads the chart as one element and offers the audio graph, with one “Net wealth” series.
    struct NetWealthChartView: View {
        let model: NetWealthReportViewModel
        @ScaledMetric private var height: CGFloat = 220

        var body: some View {
            Chart {
                ForEach(model.points) { point in
                    LineMark(
                        x: .value(model.monthColumn, point.monthTitle),
                        y: .value(model.seriesName, point.amount),
                    )
                    .accessibilityHidden(true)
                    PointMark(
                        x: .value(model.monthColumn, point.monthTitle),
                        y: .value(model.seriesName, point.amount),
                    )
                    .accessibilityHidden(true)
                }
                if model.showsZeroLine {
                    RuleMark(y: .value(model.seriesName, 0.0))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.title)
            .accessibilityValue(model.chartSummary)
            .accessibilityChartDescriptor(NetWealthChartDescriptor(model: model))
        }
    }

    /// The audio graph, built from the model's points (`NetWealthAudioGraph`).
    struct NetWealthChartDescriptor: AXChartDescriptorRepresentable {
        let title: String
        let summary: String
        let monthAxis: String
        let seriesName: String
        let currencyCode: String
        let locale: Locale
        let points: [NetWealthPointModel]

        @MainActor
        init(model: NetWealthReportViewModel) {
            title = model.title
            summary = model.chartSummary
            monthAxis = model.monthColumn
            seriesName = model.seriesName
            currencyCode = model.currencyCode
            locale = model.locale
            points = model.points
        }

        func makeChartDescriptor() -> AXChartDescriptor {
            NetWealthAudioGraph.descriptor(
                title: title,
                summary: summary,
                monthAxis: monthAxis,
                seriesName: seriesName,
                currencyCode: currencyCode,
                locale: locale,
                points: points,
            )
        }
    }

    /// One month: “Oct 2026” with its net wealth trailing, then its change from the month before. VoiceOver reads
    /// the month as the label and the amount and change as the value. At accessibility sizes each part gets its own
    /// full-width line.
    struct NetWealthRowView: View {
        let row: NetWealthPointModel
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize

        var body: some View {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading) {
                        Text(row.monthTitle)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(row.amountText)
                            .monospacedDigit()
                            .foregroundStyle(row.amountTone.color)
                            .reportFullWidthLine(minimumScale: 0.5)
                        Text(row.changeText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(alignment: .leading) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.monthTitle)
                            Spacer()
                            Text(row.amountText)
                                .monospacedDigit()
                                .foregroundStyle(row.amountTone.color)
                                .fixedSize()
                        }
                        Text(row.changeText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(row.spokenMonth)
            .accessibilityValue(row.accessibilityValue)
        }
    }

    #if os(macOS)
        /// Month | Net Wealth | Change, oldest month first, the numbers right-aligned in monospaced digits.
        struct NetWealthTable: View {
            let model: NetWealthReportViewModel

            var body: some View {
                Table(model.points) {
                    TableColumn(model.monthColumn) { point in
                        Text(point.monthTitle)
                            .accessibilityLabel(point.spokenMonth)
                    }
                    TableColumn(model.netWealthColumn) { point in
                        Text(point.amountText)
                            .monospacedDigit()
                            .foregroundStyle(point.amountTone.color)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    TableColumn(model.changeColumn) { point in
                        Text(point.changeText)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
    #endif
#endif
