//
//  UserPreferences.swift
//  money
//

import Foundation
import SwiftData

@Model
class UserPreferences {
    @Attribute(.unique) var id: String = "main"
    
    // General
    var baseCurrency: String
    var defaultAmount: Double
    var graphRange: Int // 7, 30, or 90 days
    var refreshIntervalRaw: String
    
    // Dashboard
    var cardSizeRaw: String
    
    // Data
    var selectedProviderId: String
    var enableAutoFallback: Bool
    var enableCaching: Bool
    var exchangeRateHostApiKey: String?
    var exchangeRatesApiIOKey: String?
    var exchangeRateAPIcomKey: String?
    
    // Last update
    var lastUpdateTimestamp: Date?
    
    init(
        baseCurrency: String = "USD",
        defaultAmount: Double = 100,
        graphRange: Int = 30,
        refreshInterval: RefreshInterval = .manual,
        cardSize: CardSize = .normal,
        selectedProviderId: String = "frankfurter.v2",
        enableAutoFallback: Bool = true,
        enableCaching: Bool = true,
        exchangeRateHostApiKey: String? = nil,
        exchangeRatesApiIOKey: String? = nil,
        exchangeRateAPIcomKey: String? = nil
    ) {
        self.baseCurrency = baseCurrency
        self.defaultAmount = defaultAmount
        self.graphRange = graphRange
        self.refreshIntervalRaw = refreshInterval.rawValue
        self.cardSizeRaw = cardSize.rawValue
        self.selectedProviderId = selectedProviderId
        self.enableAutoFallback = enableAutoFallback
        self.enableCaching = enableCaching
        self.exchangeRateHostApiKey = exchangeRateHostApiKey
        self.exchangeRatesApiIOKey = exchangeRatesApiIOKey
        self.exchangeRateAPIcomKey = exchangeRateAPIcomKey
    }
    
    var refreshInterval: RefreshInterval {
        get { RefreshInterval(rawValue: refreshIntervalRaw) ?? .manual }
        set { refreshIntervalRaw = newValue.rawValue }
    }
    
    var cardSize: CardSize {
        get { CardSize(rawValue: cardSizeRaw) ?? .normal }
        set { cardSizeRaw = newValue.rawValue }
    }
}
