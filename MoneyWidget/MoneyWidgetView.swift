import WidgetKit
import SwiftUI
import Charts
import MoneyKit

struct MoneyWidgetEntryView: View {
    var entry: CurrencyWidgetEntry
    @Environment(\.widgetFamily) private var family
    private let formatter = CurrencyFormatter()
    private var usesECB: Bool {
        entry.source == "frankfurter.app" || entry.source == "frankfurter.dev" ||
        entry.historySource == "frankfurter.app" || entry.historySource == "frankfurter.dev"
    }
    private var converted: Double? {
        guard let rate = entry.exchangeRate, entry.amount.isFinite, entry.amount >= 0 else { return nil }
        let result = entry.amount * rate
        return result.isFinite ? result : nil
    }
    private var color: Color {
        guard let first = entry.points.first, let last = entry.points.last else { return .secondary }
        return last.value >= first.value ? .green : .red
    }
    private var domain: ClosedRange<Double> {
        let low = entry.points.map(\.value).min() ?? 0
        let high = entry.points.map(\.value).max() ?? 1
        let padding = max((high - low) * 0.1, abs(high) * 0.0005, 0.00000001)
        return (low - padding)...(high + padding)
    }
    private var chartSamples: [(point: RatePoint, segment: Int)] {
        var segment = 0
        return entry.points.enumerated().map { index, point in
            if index > 0, point.date.timeIntervalSince(entry.points[index - 1].date) > 5 * 86400 { segment += 1 }
            return (point, segment)
        }
    }
    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("\(entry.sourceCurrency) / \(entry.targetCurrency)").font(.headline)
                    Spacer()
                    Image(systemName: "globe").foregroundStyle(.secondary)
                }
                Text(CurrencyCatalog.shared[entry.targetCurrency]?.name ?? entry.targetCurrency)
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
                // Name the currency: "368,040" alone is ambiguous on the desktop.
                Text(converted.map { formatter.amount($0, in: entry.targetCurrency, withCode: true) } ?? "—")
                    .font(.system(size: 28, weight: .medium, design: .rounded))
                    .minimumScaleFactor(0.5).lineLimit(1).monospacedDigit()
                Text("For \(formatter.amount(entry.amount, in: entry.sourceCurrency)) \(entry.sourceCurrency)")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                if let error = entry.error {
                    Text(error).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                if let date = entry.lastUpdate {
                    Text("Rate: \(RateDate.display(date))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if entry.source == "exchangerate-api.com" || entry.source == "open.er-api.com" {
                    Link("Rates by ExchangeRate-API", destination: URL(string: "https://www.exchangerate-api.com")!).font(.caption2)
                }
                if usesECB {
                    Link("Derived from ECB rates", destination: URL(string: "https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html")!).font(.caption2)
                }
                if entry.source == "jsdelivr.currency-api" || entry.historySource == "jsdelivr.currency-api" {
                    Text("Community rates").font(.caption2).foregroundStyle(.secondary)
                }
            }
            if family == .systemMedium {
                VStack(alignment: .leading, spacing: 8) {
                    Text("RECENT HISTORY").font(.caption2.weight(.semibold)).tracking(0.5).foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                    if entry.points.count >= 2 {
                        Chart {
                            ForEach(chartSamples, id: \.point.date) { sample in
                                LineMark(x: .value("Date", sample.point.date), y: .value("Rate", sample.point.value),
                                         series: .value("Series", sample.segment))
                                    .lineStyle(StrokeStyle(lineWidth: 1.5)).foregroundStyle(color)
                            }
                        }
                        .chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(domain: domain)
                        .chartXScale(domain: Date().addingTimeInterval(-30 * 86400)...Date())
                        .accessibilityLabel("\(entry.points.count) saved historical observations")
                        if let first = entry.points.first, let last = entry.points.last, first.value > 0 {
                            Text(formatter.percent((last.value / first.value - 1) * 100))
                                .font(.caption.weight(.semibold)).foregroundStyle(color)
                        }
                    } else {
                        Image(systemName: "chart.xyaxis.line").font(.largeTitle).foregroundStyle(.tertiary)
                        Text("Open this pair in Money to load history.").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 115)
            }
        }
        // A click anywhere outside the attribution links opens Money on this pair.
        .widgetURL(MoneyDeepLink.pairURL(base: entry.sourceCurrency, quote: entry.targetCurrency))
    }
}
