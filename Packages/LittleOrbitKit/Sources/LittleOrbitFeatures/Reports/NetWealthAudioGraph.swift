#if canImport(Accessibility)
    import Accessibility
    import Foundation

    /// The net wealth report's audio graph (UI Designer's slice 6 spec): the report question and its caption, a
    /// categorical Month axis, an amount axis read in the shown currency, and one series, “Net wealth”. Each point
    /// has no label of its own, so VoiceOver reads it once, as its month and amount (as on #310).
    enum NetWealthAudioGraph {
        static func descriptor(
            title: String,
            summary: String,
            monthAxis: String,
            seriesName: String,
            currencyCode: String,
            locale: Locale,
            points: [NetWealthPointModel],
        ) -> AXChartDescriptor {
            let values = points.map(\.amount)
            let yAxis = AXNumericDataAxisDescriptor(
                title: seriesName,
                range: min(values.min() ?? 0, 0)...max(values.max() ?? 0, 1),
                gridlinePositions: [],
            ) { value in
                Decimal(value).formatted(.currency(code: currencyCode).locale(locale))
            }
            let series = AXDataSeriesDescriptor(
                name: seriesName,
                isContinuous: true,
                dataPoints: points.map { point in
                    AXDataPoint(x: point.monthTitle, y: point.amount, additionalValues: [], label: nil)
                },
            )
            return AXChartDescriptor(
                title: title,
                summary: summary,
                xAxis: AXCategoricalDataAxisDescriptor(title: monthAxis, categoryOrder: points.map(\.monthTitle)),
                yAxis: yAxis,
                additionalAxes: [],
                series: [series],
            )
        }
    }
#endif
