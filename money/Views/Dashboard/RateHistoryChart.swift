import SwiftUI
import Charts
import Accessibility
import MoneyKit

struct RateHistoryChart: View {
    let data: [HistoricalDataPoint]
    let days: Int
    var compact = false
    var tint: Color = .mint
    @State private var selectedDate: Date?

    private var yDomain: ClosedRange<Double> {
        let low = data.map(\.rate).min() ?? 0
        let high = data.map(\.rate).max() ?? 1
        let padding = max((high - low) * 0.16, abs(high) * 0.0005, 0.00000001)
        return (low - padding)...(high + padding)
    }
    private var selected: HistoricalDataPoint? {
        guard let selectedDate else { return nil }
        return data.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }
    private var segments: [(point: HistoricalDataPoint, segment: Int)] {
        var segment = 0
        return data.enumerated().map { index, point in
            if index > 0, point.date.timeIntervalSince(data[index - 1].date) > 5 * 86400 { segment += 1 }
            return (point, segment)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !compact {
                HStack {
                    Text(selected.map { RateDate.display($0.date) } ?? "Move over the chart to explore")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let selected { Text(selected.rate, format: .number.precision(.significantDigits(6))).monospacedDigit() }
                }
                .appFont(.caption)
                .accessibilityHidden(true)
            }
            Chart {
                ForEach(segments, id: \.point.id) { sample in
                    LineMark(x: .value("Date", sample.point.date), y: .value("Rate", sample.point.rate),
                             series: .value("Series", sample.segment))
                        .foregroundStyle(tint)
                        .lineStyle(StrokeStyle(lineWidth: compact ? 1.5 : 2.5, lineCap: .round, lineJoin: .round))
                    if !compact {
                        AreaMark(x: .value("Date", sample.point.date),
                                 yStart: .value("Baseline", yDomain.lowerBound),
                                 yEnd: .value("Rate", sample.point.rate), series: .value("Series", sample.segment))
                            .foregroundStyle(LinearGradient(colors: [tint.opacity(0.18), tint.opacity(0.01)], startPoint: .top, endPoint: .bottom))
                    }
                }
                if let selected, !compact {
                    RuleMark(x: .value("Selected", selected.date))
                        .foregroundStyle(.secondary.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    PointMark(x: .value("Selected date", selected.date), y: .value("Selected rate", selected.rate))
                        .foregroundStyle(tint)
                        .symbolSize(45)
                }
            }
            .chartYScale(domain: yDomain)
            .chartXScale(domain: Date().addingTimeInterval(-Double(days) * 86400)...Date())
            .chartXAxis(compact ? .hidden : .automatic)
            .chartYAxis(compact ? .hidden : .automatic)
            .chartXSelection(value: $selectedDate)
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Color.clear
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                if let frame = proxy.plotFrame {
                                    let x = location.x - geometry[frame].origin.x
                                    selectedDate = proxy.value(atX: x, as: Date.self)
                                }
                            case .ended: selectedDate = nil
                            }
                        }
                }
            }
            .accessibilityLabel("Exchange rate history, \(data.count) observations over \(days) days")
            // VoiceOver: per-point values and an Audio Graph (VO-Shift-S on the chart).
            .accessibilityChartDescriptor(RateChartDescriptor(data: data, days: days))
        }
    }
}

/// Describes the history chart to VoiceOver, so each observation can be read and the
/// line can be played as an Audio Graph.
struct RateChartDescriptor: AXChartDescriptorRepresentable {
    let data: [HistoricalDataPoint]
    let days: Int

    func makeChartDescriptor() -> AXChartDescriptor {
        let times = data.map { $0.date.timeIntervalSince1970 }
        let rates = data.map(\.rate)
        let xAxis = AXNumericDataAxisDescriptor(title: String(localized: "Date"), range: Self.range(times),
                                                gridlinePositions: []) { RateDate.display(Date(timeIntervalSince1970: $0)) }
        let yAxis = AXNumericDataAxisDescriptor(title: String(localized: "Rate"), range: Self.range(rates),
                                                gridlinePositions: []) { $0.formatted(.number.precision(.significantDigits(6))) }
        let series = AXDataSeriesDescriptor(name: String(localized: "Exchange rate"), isContinuous: true,
            dataPoints: data.map { AXDataPoint(x: $0.date.timeIntervalSince1970, y: $0.rate) })
        return AXChartDescriptor(title: String(localized: "Exchange rate history, last \(days) days"), summary: nil,
                                 xAxis: xAxis, yAxis: yAxis, additionalAxes: [], series: [series])
    }

    private static func range(_ values: [Double]) -> ClosedRange<Double> {
        let low = values.min() ?? 0, high = values.max() ?? 1
        return low < high ? low...high : (low - 1)...(high + 1)
    }
}
