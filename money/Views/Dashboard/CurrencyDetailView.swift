import SwiftUI
import MoneyKit

struct CurrencyDetailView: View {
    @Bindable var viewModel: DashboardViewModel
    let currency: Currency
    var compact = false
    @Environment(\.textScale) private var textScale

    private var points: [HistoricalDataPoint] { viewModel.historicalData(for: currency.code) }
    private var change: Double? { viewModel.periodChange(for: currency.code) }
    private var tint: Color { (change ?? 0) < 0 ? .red : MoneyColors.tint }
    /// The same meaning as `tint`, dark or light enough to read as small text.
    private var textTint: Color { (change ?? 0) < 0 ? MoneyColors.negativeText : MoneyColors.positiveText }
    private var limitedHistory: Bool {
        // Only meaningful once a chart is drawn; fewer points show "No history yet".
        guard points.count >= 2, let first = points.first, let last = points.last else { return false }
        return points.count < max(2, viewModel.period.rawValue / 2)
            || last.date.timeIntervalSince(first.date) < Double(viewModel.period.rawValue) * 86400 * 0.6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 14 : 24) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(viewModel.baseCurrency) / \(currency.code)")
                        .appFont(size: compact ? 21 : 28, weight: .bold)
                        .foregroundStyle(.primary)
                        .accessibilityLabel("\(viewModel.baseCurrency) to \(currency.code)")
                        .accessibilityAddTraits(.isHeader)
                    Text(currency.name).foregroundStyle(.secondary).appFont(.body)
                }
                Spacer()
                Text(currency.flag).appFont(size: compact ? 25 : 36).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(viewModel.exchangeRates[currency.code].map { viewModel.formatter.rate($0.rate) } ?? "—")
                        .appFont(size: compact ? 34 : 52, weight: .medium, design: .rounded)
                        .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    Text(currency.code).appFont(size: compact ? 18 : 23, weight: .semibold).foregroundStyle(.primary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(rateAccessibilityText)
                HStack(spacing: 6) {
                    if let change {
                        Image(systemName: change < 0 ? "arrow.down.right" : "arrow.up.right")
                        Text(viewModel.formatter.percent(change)).monospacedDigit()
                        Text(limitedHistory ? "over available history" : "over \(viewModel.period.label)").foregroundStyle(.secondary)
                    } else {
                        Text("Units per 1 \(viewModel.baseCurrency)").foregroundStyle(.secondary)
                    }
                }
                .appFont(.callout, weight: .medium).foregroundStyle(textTint)
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 4) {
                ForEach(ChartPeriod.allCases) { period in
                    Button { viewModel.setPeriod(period) } label: {
                        Text(period.label)
                            .appFont(size: compact ? 13 : 14, weight: .semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(viewModel.period == period ? tint.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .foregroundStyle(viewModel.period == period ? textTint : .primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(period.accessibilityName)
                    .help(period.accessibilityName)
                    .accessibilityAddTraits(viewModel.period == period ? .isSelected : [])
                }
            }
            Group {
                if points.count >= 2 {
                    RateHistoryChart(data: points, days: viewModel.period.rawValue, tint: tint)
                } else if viewModel.isLoadingHistory || viewModel.isLoading {
                    ProgressView(viewModel.isLoading ? "Loading rates…" : "Loading historical rates…")
                        .appFont(.body)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView("No history yet", systemImage: "chart.xyaxis.line",
                        description: Text(viewModel.historyMessages[currency.code] ?? "Historical rates are unavailable for this pair."))
                }
            }
            .frame(height: (compact ? 150 : 260) * max(1, textScale))
            if viewModel.isLoadingHistory && points.count >= 2 {
                Label("Updating history…", systemImage: "arrow.clockwise").appFont(.caption).foregroundStyle(.secondary)
            }
            if limitedHistory {
                Label("Limited history · \(points.count) daily observations available", systemImage: "info.circle")
                    .appFont(.caption).foregroundStyle(.secondary)
            }
            if points.count >= 2, let message = viewModel.historyMessages[currency.code] {
                Label(message, systemImage: "wifi.slash").appFont(.caption).foregroundStyle(MoneyColors.warningText)
            }
            if !compact, points.count >= 2 {
                HStack {
                    statistic("Period low", value: points.map(\.rate).min())
                    Spacer()
                    statistic("Period high", value: points.map(\.rate).max())
                    Spacer()
                    statistic("Observations", text: "\(points.count)")
                }
                .padding(.vertical, 18)
                .overlay(alignment: .top) { Divider() }
            }
            if let converted = viewModel.convertedAmount(for: currency.code) {
                HStack {
                    Text("\(viewModel.formatter.amount(viewModel.amount, in: viewModel.baseCurrency)) \(viewModel.baseCurrency)")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                    Spacer()
                    Text(viewModel.formatter.amount(converted, in: currency.code, withCode: true)).fontWeight(.semibold)
                }
                .appFont(compact ? .callout : .body).monospacedDigit()
                .accessibilityElement(children: .combine)
                .padding(compact ? 10 : 16)
                .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 4) {
                if let rate = viewModel.exchangeRates[currency.code] {
                    Text("Rate: \(viewModel.sourceName(rate.source)) · \(RateDate.display(rate.timestamp))")
                    if rate.source != "identity", rate.isStale {
                        Label("Observation more than two days old", systemImage: "clock.badge.exclamationmark").foregroundStyle(MoneyColors.warningText)
                    }
                }
                if points.count >= 2 {
                    Text("History: \(viewModel.sourceName(viewModel.historySources[currency.code])) · \(viewModel.historySources[currency.code] == CurrencyProviders.communityID ? "sampled days" : "daily observations")")
                }
                RateAttributionView(sources: Set([viewModel.exchangeRates[currency.code]?.source, viewModel.historySources[currency.code]].compactMap { $0 }))
                Text("Reference rates · bank and cash exchange rates may differ.")
                if let caveat = MoneyKit.CurrencyCatalog.shared[currency.code]?.caveat { Text(caveat) }
            }
            .appFont(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(compact ? 16 : 32)
    }

    private var rateAccessibilityText: String {
        guard let rate = viewModel.exchangeRates[currency.code] else { return "Rate unavailable" }
        return "1 \(viewModel.baseCurrency) equals \(viewModel.formatter.rate(rate.rate)) \(currency.code)"
    }

    private func statistic(_ title: String, value: Double? = nil, text: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).appFont(.caption).foregroundStyle(.secondary)
            Text(text ?? value.map { viewModel.formatter.rate($0) } ?? "—")
                .appFont(.body, weight: .medium).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
