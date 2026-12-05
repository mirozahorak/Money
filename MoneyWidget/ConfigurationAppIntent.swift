//
//  ConfigurationAppIntent.swift
//  MoneyWidget
//

import WidgetKit
import AppIntents
import MoneyKit

struct CurrencyWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Currency Configuration"
    static var description = IntentDescription("Configure the source currency, target currency, and amount to convert.")
    
    @Parameter(title: "Follow Money watchlist", default: true)
    var followWatchlist: Bool?

    @Parameter(title: "Source Currency", default: "EUR")
    var sourceCurrency: String
    
    @Parameter(title: "Target Currency", default: "USD")
    var targetCurrency: String
    
    @Parameter(title: "Amount", default: 1.0)
    var amount: Double
    
    init() {}
    
    init(sourceCurrency: String, targetCurrency: String, amount: Double) {
        self.followWatchlist = false
        self.sourceCurrency = sourceCurrency
        self.targetCurrency = targetCurrency
        self.amount = amount
    }
}

// MARK: - Currency Options Provider
struct CurrencyOptionsProvider: DynamicOptionsProvider {
    func results() async throws -> [String] {
        return CurrencyWidgetData.allCurrencyCodes
    }
}

// MARK: - Currency Data for Widget
struct CurrencyWidgetData {
    static var allCurrencyCodes: [String] { CurrencyCatalog.shared.selectable.map(\.code) }
}
