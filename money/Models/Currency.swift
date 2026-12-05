//
//  Currency.swift
//  money
//

import Foundation
import MoneyKit
import SwiftData

enum Continent: String, Codable, CaseIterable, Identifiable {
    case africa = "Africa"
    case asia = "Asia"
    case europe = "Europe"
    case northAmerica = "North America"
    case southAmerica = "South America"
    case oceania = "Oceania"
    case global = "Global"
    
    var id: String { rawValue }
    
    var emoji: String {
        switch self {
        case .africa: return "🌍"
        case .asia: return "🌏"
        case .europe: return "🌍"
        case .northAmerica: return "🌎"
        case .southAmerica: return "🌎"
        case .oceania: return "🌏"
        case .global: return "🌐"
        }
    }
}

enum CardSize: String, Codable, CaseIterable, Identifiable {
    case compact = "Compact"
    case normal = "Normal"
    case large = "Large"
    
    var id: String { rawValue }
}

enum RefreshInterval: String, Codable, CaseIterable, Identifiable {
    case manual = "Manual"
    case hourly = "Hourly"
    case daily = "Daily"
    
    var id: String { rawValue }
    
    var timeInterval: TimeInterval? {
        switch self {
        case .manual: return nil
        case .hourly: return 3600
        case .daily: return 86400
        }
    }
}

@Model
class Currency {
    @Attribute(.unique) var code: String
    var name: String
    var country: String
    var continent: String
    var flag: String
    var isSelected: Bool
    var sortOrder: Int
    
    init(
        code: String,
        name: String,
        country: String,
        continent: Continent,
        flag: String,
        isSelected: Bool = false,
        sortOrder: Int = 0
    ) {
        self.code = code
        self.name = name
        self.country = country
        self.continent = continent.rawValue
        self.flag = flag
        self.isSelected = isSelected
        self.sortOrder = sortOrder
    }
    
    var continentEnum: Continent {
        Continent(rawValue: continent) ?? .europe
    }
}

/// A plain catalogue entry for pickers. Built once; unlike `Currency.allCurrencies` it does
/// not create SwiftData objects every time a view body runs.
struct CurrencyChoice: Identifiable, Hashable, Sendable {
    let code: String
    let name: String
    let country: String
    let continent: Continent
    let flag: String
    var id: String { code }
    /// "🇺🇬 UGX – Ugandan Shilling"
    var menuTitle: String { "\(flag) \(code) – \(name)" }
}

// The shared catalog hides withdrawn codes and carries ISO minor units.
extension Currency {
    static let choices: [CurrencyChoice] = MoneyKit.CurrencyCatalog.shared.selectable.map { item in
        let region = item.code == "EUR" ? "EU" : String(item.code.prefix(2))
        let flag = region.unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) }.map(String.init).joined()
        return CurrencyChoice(code: item.code, name: item.name, country: item.country,
            continent: Continent(rawValue: item.continent.rawValue) ?? .global,
            flag: ["XAF", "XOF", "XCD", "XDR"].contains(item.code) ? "🌐" : flag)
    }

    static let validCodes: Set<String> = Set(choices.map(\.code))

    static func choice(for code: String) -> CurrencyChoice? { choices.first { $0.code == code } }

    /// New SwiftData objects, for seeding the store only. Pickers use `choices`.
    static var allCurrencies: [Currency] {
        choices.map { Currency(code: $0.code, name: $0.name, country: $0.country, continent: $0.continent, flag: $0.flag) }
    }
}
