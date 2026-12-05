//
//  SettingsManager.swift
//  money
//

import Foundation
import MoneyKit
import SwiftData
import SwiftUI

@Observable
final class SettingsManager {
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    private let credentialStore: any CredentialStore
    private var providerKeys: [String: String] = [:]
    private(set) var credentialRevision = 0
    private(set) var credentialError: String?
    private(set) var storageError: String?
    
    private(set) var preferences: UserPreferences?
    
    init(modelContainer: ModelContainer, credentialStore: any CredentialStore = KeychainCredentialStore()) {
        self.modelContainer = modelContainer
        self.modelContext = ModelContext(modelContainer)
        self.credentialStore = credentialStore
        self.modelContext.autosaveEnabled = true
        
        loadPreferences()
        loadCredentials()
    }
    
    // MARK: - Preferences Management
    
    private func loadPreferences() {
        let descriptor = FetchDescriptor<UserPreferences>()
        
        if let existing = try? modelContext.fetch(descriptor).first {
            preferences = existing
        } else {
            // Create default preferences
            let newPreferences = UserPreferences()
            modelContext.insert(newPreferences)
            try? modelContext.save()
            preferences = newPreferences
        }
    }
    
    func savePreferences() {
        do {
            try modelContext.save()
            storageError = nil
        } catch {
            storageError = "Changes could not be saved. Keep Money open and check available disk space."
        }
        NotificationCenter.default.post(name: .preferencesChanged, object: self)
    }

    private func loadCredentials() {
        guard let preferences else { return }
        let legacy: [(String, ReferenceWritableKeyPath<UserPreferences, String?>)] = [
            ("exchangerate.host", \.exchangeRateHostApiKey),
            ("exchangeratesapi.io", \.exchangeRatesApiIOKey),
            ("exchangerate-api.com", \.exchangeRateAPIcomKey)]
        for (id, keyPath) in legacy {
            do {
                if let oldKey = preferences[keyPath: keyPath], !oldKey.isEmpty {
                    // Retain the original until the replacement has been read back.
                    providerKeys[id] = oldKey
                    try credentialStore.write(oldKey, for: id)
                    guard try credentialStore.read(id) == oldKey else { throw CredentialError(status: -1) }
                    preferences[keyPath: keyPath] = nil
                    do { try modelContext.save() }
                    catch { preferences[keyPath: keyPath] = oldKey; throw error }
                } else {
                    providerKeys[id] = try credentialStore.read(id)
                }
            } catch {
                credentialError = "Provider keys could not be accessed securely. Any existing key has been retained. Try again after unlocking your Mac."
            }
        }
    }

    private func setCredential(_ value: String?, for id: String) {
        let normalized = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = normalized?.isEmpty == false ? normalized : nil
        do {
            try credentialStore.write(key, for: id)
            providerKeys[id] = key
            credentialRevision += 1
            credentialError = nil
            // Preserve these schema fields for migration, but never write new keys here.
            switch id {
            case "exchangerate.host": preferences?.exchangeRateHostApiKey = nil
            case "exchangeratesapi.io": preferences?.exchangeRatesApiIOKey = nil
            default: preferences?.exchangeRateAPIcomKey = nil
            }
            savePreferences()
        } catch {
            credentialError = "The API key could not be saved in Keychain. Your previous key is unchanged."
        }
    }
    
    // MARK: - Getters
    
    var baseCurrency: String {
        preferences?.baseCurrency ?? "USD"
    }
    
    var defaultAmount: Double {
        preferences?.defaultAmount ?? 100
    }
    
    var graphRange: Int {
        preferences?.graphRange ?? 30
    }
    
    var refreshInterval: RefreshInterval {
        preferences?.refreshInterval ?? .manual
    }
    
    var cardSize: CardSize {
        preferences?.cardSize ?? .normal
    }
    
    var selectedProviderId: String {
        // The community feed used to be selectable. It is now an opt-in, manual extra,
        // so a saved choice of it falls back to the default source.
        guard let id = preferences?.selectedProviderId, id != CurrencyProviders.communityID else {
            return CurrencyProviders.default().id
        }
        return id
    }
    
    var enableAutoFallback: Bool {
        preferences?.enableAutoFallback ?? true
    }
    
    var enableCaching: Bool {
        preferences?.enableCaching ?? true
    }
    
    var exchangeRateHostApiKey: String? {
        providerKeys["exchangerate.host"]
    }
    
    var exchangeRatesApiIOKey: String? {
        providerKeys["exchangeratesapi.io"]
    }
    
    var exchangeRateAPIcomKey: String? {
        providerKeys["exchangerate-api.com"]
    }
    
    var lastUpdateTimestamp: Date? {
        preferences?.lastUpdateTimestamp
    }
    
    // MARK: - Setters
    
    func setBaseCurrency(_ currency: String) {
        guard Currency.validCodes.contains(currency) else { return }
        preferences?.baseCurrency = currency
        savePreferences()
    }
    
    func setDefaultAmount(_ amount: Double) {
        guard amount.isFinite, amount >= 0 else { return }
        preferences?.defaultAmount = amount
        savePreferences()
    }
    
    func setGraphRange(_ days: Int) {
        preferences?.graphRange = days
        savePreferences()
    }
    
    func setRefreshInterval(_ interval: RefreshInterval) {
        preferences?.refreshInterval = interval
        savePreferences()
    }
    
    func setCardSize(_ size: CardSize) {
        preferences?.cardSize = size
        savePreferences()
    }
    
    func setSelectedProvider(_ providerId: String) {
        preferences?.selectedProviderId = providerId
        savePreferences()
    }
    
    func setEnableAutoFallback(_ enabled: Bool) {
        preferences?.enableAutoFallback = enabled
        savePreferences()
    }
    
    func setEnableCaching(_ enabled: Bool) {
        preferences?.enableCaching = enabled
        savePreferences()
    }
    
    func setExchangeRateHostApiKey(_ apiKey: String?) {
        setCredential(apiKey, for: "exchangerate.host")
    }
    
    func setExchangeRatesApiIOKey(_ apiKey: String?) {
        setCredential(apiKey, for: "exchangeratesapi.io")
    }
    
    func setExchangeRateAPIcomKey(_ apiKey: String?) {
        setCredential(apiKey, for: "exchangerate-api.com")
    }
    
    func updateLastUpdateTimestamp() {
        preferences?.lastUpdateTimestamp = Date()
        savePreferences()
    }
    
    // MARK: - Available Currencies
    
    func getSelectedCurrencies() -> [Currency] {
        let descriptor = FetchDescriptor<Currency>(
            predicate: #Predicate { $0.isSelected },
            sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.code)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }
    
    func getAllCurrencies() -> [Currency] {
        let descriptor = FetchDescriptor<Currency>(
            sortBy: [SortDescriptor(\.continent), SortDescriptor(\.code)]
        )
        return ((try? modelContext.fetch(descriptor)) ?? []).filter {
            MoneyKit.CurrencyCatalog.shared[$0.code]?.status != .deprecated || $0.isSelected
        }
    }
    
    func getCurrenciesByContinent(_ continent: Continent) -> [Currency] {
        let descriptor = FetchDescriptor<Currency>(
            predicate: #Predicate { $0.continent == continent.rawValue },
            sortBy: [SortDescriptor(\.code)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }
    
    func toggleCurrencySelection(_ currency: Currency) {
        currency.isSelected.toggle()
        if currency.isSelected {
            let selected = getSelectedCurrencies()
            currency.sortOrder = selected.count
        }
        savePreferences()
    }
    
    func reorderSelectedCurrencies(from source: IndexSet, to destination: Int) {
        var selected = getSelectedCurrencies()
        selected.move(fromOffsets: source, toOffset: destination)
        
        for (index, currency) in selected.enumerated() {
            currency.sortOrder = index
        }
        savePreferences()
    }
    
    // MARK: - Initialization
    
    func initializeCurrenciesIfNeeded(locale: Locale = .current) {
        let existing = (try? modelContext.fetch(FetchDescriptor<Currency>())) ?? []
        let codes = Set(existing.map(\.code))
        let all = Currency.allCurrencies // seeding: new SwiftData objects
        // New users start with the main world currencies plus their region's neighbours,
        // leaving out both the base and their own local currency (Welcome offers that as the base).
        let starter = existing.isEmpty
            ? DefaultWatchlist.suggested(region: locale.region?.identifier,
                                         excluding: Set([baseCurrency, locale.currency?.identifier].compactMap { $0 }),
                                         available: Set(all.map(\.code)))
            : []
        for currency in all where !codes.contains(currency.code) {
            if let position = starter.firstIndex(of: currency.code) {
                currency.isSelected = true
                currency.sortOrder = position
            }
            modelContext.insert(currency)
        }
        try? modelContext.save()
    }
}
