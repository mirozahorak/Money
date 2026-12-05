//
//  CurrencyCardView.swift
//  money
//

import SwiftUI

struct CurrencyCardView: View {
    let currency: Currency
    let convertedAmount: Double?
    let exchangeRate: Double?
    let change24h: Double?
    let historicalData: [HistoricalDataPoint]
    let cardSize: CardSize
    
    private var changeColor: Color {
        guard let change = change24h else { return .secondary }
        return change >= 0 ? .green : .red
    }
    
    private var changeSymbol: String {
        guard let change = change24h else { return "•" }
        return change >= 0 ? "▲" : "▼"
    }
    
    private var formattedChange: String {
        guard let change = change24h else { return "--" }
        return String(format: "%.2f%%", abs(change))
    }
    
    private var numberFormatter: NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency.code
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        return formatter
    }
    
    private var rateFormatter: NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 4
        formatter.minimumFractionDigits = 2
        return formatter
    }
    
    var body: some View {
        Group {
            switch cardSize {
            case .compact:
                compactCard
            case .normal:
                normalCard
            case .large:
                largeCard
            }
        }
        .background(Color(.controlBackgroundColor))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
    }
    
    // MARK: - Compact Card
    private var compactCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(currency.flag)
                    .font(.title2)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(currency.code)
                        .font(.headline)
                    Text(currency.country)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
            }
            
            if let amount = convertedAmount {
                Text(numberFormatter.string(from: NSNumber(value: amount)) ?? "--")
                    .font(.title3.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text("--")
                    .font(.title3.bold())
                    .foregroundStyle(.secondary)
            }
            
            HStack {
                if let rate = exchangeRate {
                    Text("1 = \(rateFormatter.string(from: NSNumber(value: rate)) ?? "--")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                HStack(spacing: 2) {
                    Text(changeSymbol)
                        .font(.caption)
                    Text(formattedChange)
                        .font(.caption)
                }
                .foregroundStyle(changeColor)
            }
        }
        .padding(12)
        .frame(minWidth: 140, minHeight: 100)
    }
    
    // MARK: - Normal Card
    private var normalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(currency.flag)
                    .font(.title)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(currency.code)
                        .font(.headline)
                    Text(currency.country)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                HStack(spacing: 4) {
                    Text(changeSymbol)
                    Text(formattedChange)
                }
                .font(.callout)
                .foregroundStyle(changeColor)
            }
            
            if let amount = convertedAmount {
                Text(numberFormatter.string(from: NSNumber(value: amount)) ?? "--")
                    .font(.system(size: 28, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text("--")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            
            HStack {
                if let rate = exchangeRate {
                    Text("Rate: \(rateFormatter.string(from: NSNumber(value: rate)) ?? "--")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
            }
            
            // Mini chart
            if historicalData.count >= 2 {
                MiniChartView(
                    data: historicalData,
                    lineColor: change24h ?? 0 >= 0 ? .green : .red,
                    showFill: true
                )
                .frame(height: 40)
            }
        }
        .padding(16)
        .frame(minWidth: 180, minHeight: 160)
    }
    
    // MARK: - Large Card
    private var largeCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(currency.flag)
                    .font(.system(size: 40))
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(currency.code)
                        .font(.title2.bold())
                    Text(currency.country)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(changeSymbol)
                        Text(formattedChange)
                    }
                    .font(.title3)
                    .foregroundStyle(changeColor)
                    
                    if let rate = exchangeRate {
                        Text("Rate: \(rateFormatter.string(from: NSNumber(value: rate)) ?? "--")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            
            if let amount = convertedAmount {
                Text(numberFormatter.string(from: NSNumber(value: amount)) ?? "--")
                    .font(.system(size: 36, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text("--")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            
            // Mini chart
            if historicalData.count >= 2 {
                MiniChartView(
                    data: historicalData,
                    lineColor: change24h ?? 0 >= 0 ? .green : .red,
                    showFill: true
                )
                .frame(height: 60)
            }
        }
        .padding(20)
        .frame(minWidth: 240, minHeight: 200)
    }
}

// MARK: - Preview
#Preview {
    let sampleCurrency = Currency(
        code: "EUR",
        name: "Euro",
        country: "European Union",
        continent: .europe,
        flag: "🇪🇺"
    )
    
    let sampleData = [
        HistoricalDataPoint(date: Date().addingTimeInterval(-86400 * 4), rate: 1.08),
        HistoricalDataPoint(date: Date().addingTimeInterval(-86400 * 3), rate: 1.09),
        HistoricalDataPoint(date: Date().addingTimeInterval(-86400 * 2), rate: 1.07),
        HistoricalDataPoint(date: Date().addingTimeInterval(-86400), rate: 1.10),
        HistoricalDataPoint(date: Date(), rate: 1.12)
    ]
    
    VStack(spacing: 16) {
        CurrencyCardView(
            currency: sampleCurrency,
            convertedAmount: 112.50,
            exchangeRate: 1.125,
            change24h: 2.5,
            historicalData: sampleData,
            cardSize: .compact
        )
        .frame(width: 160)
        
        CurrencyCardView(
            currency: sampleCurrency,
            convertedAmount: 112.50,
            exchangeRate: 1.125,
            change24h: -1.2,
            historicalData: sampleData,
            cardSize: .normal
        )
        .frame(width: 200)
    }
    .padding()
}
