//
//  CurrencySelectorView.swift
//  money
//

import SwiftUI
import SwiftData
import MoneyKit

struct CurrencySelectorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(DashboardViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss
    
    let onComplete: ([Currency]) -> Void
    
    @State private var settingsManager: SettingsManager?
    @State private var searchText = ""
    @State private var expandedContinents: Set<String> = Set(Continent.allCases.map(\.rawValue))
    @Environment(\.textScale) private var textScale
    
    // Grouped currencies by continent
    private var groupedCurrencies: [(continent: Continent, currencies: [Currency])] {
        guard let settingsManager = settingsManager else { return [] }
        
        let allCurrencies = settingsManager.getAllCurrencies()
        let filtered = allCurrencies.filter { currency in
            searchText.isEmpty ||
            currency.code.localizedCaseInsensitiveContains(searchText) ||
            currency.name.localizedCaseInsensitiveContains(searchText) ||
            currency.country.localizedCaseInsensitiveContains(searchText)
        }
        
        let grouped = Dictionary(grouping: filtered) { $0.continentEnum }
        
        return Continent.allCases.compactMap { continent in
            guard let currencies = grouped[continent], !currencies.isEmpty else { return nil }
            return (continent: continent, currencies: currencies.sorted { $0.code < $1.code })
        }
    }
    
    var body: some View {
        Group {
            if let settingsManager = settingsManager {
                mainContent(settingsManager: settingsManager)
            } else {
                VStack {
                    ProgressView("Loading…")
                }
                .frame(minWidth: 500, minHeight: 400)
                .onAppear {
                    settingsManager = viewModel.settingsManager
                }
            }
        }
        .frame(minWidth: 500, minHeight: 600)
    }
    
    private func mainContent(settingsManager: SettingsManager) -> some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                TextField("Search currencies", text: $searchText, prompt: Text("Code, name or country"))
                    .textFieldStyle(.roundedBorder)
                    .appFont(.body)
                    .frame(width: 250 * min(textScale, 1.3))
                    .accessibilityLabel("Search currencies")
                
                Spacer()
                
                Menu {
                    Button("Select all currencies") {
                        selectAll(settingsManager: settingsManager)
                    }
                    Button("Deselect all currencies") {
                        deselectAll(settingsManager: settingsManager)
                    }
                    Divider()
                    Button("Expand All") {
                        expandedContinents = Set(Continent.allCases.map { $0.rawValue })
                    }
                    Button("Collapse All") {
                        expandedContinents.removeAll()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .appFont(.title2)
                }
                .menuStyle(.borderlessButton)
                .accessibilityLabel("Currency selection options")
                
                Button("Done") {
                    let selected = settingsManager.getSelectedCurrencies()
                    onComplete(selected)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .help("Close the list. Changes are saved as you make them.")
            }
            .padding()
            
            Divider()
            
            // Currency List
            List {
                ForEach(groupedCurrencies, id: \.continent) { group in
                    Section {
                        if expandedContinents.contains(group.continent.rawValue) {
                            ForEach(group.currencies) { currency in
                                CurrencyRow(
                                    currency: currency,
                                    isSelected: currency.isSelected
                                ) {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        settingsManager.toggleCurrencySelection(currency)
                                    }
                                }
                            }
                        }
                    } header: {
                        ContinentHeader(
                            continent: group.continent,
                            count: group.currencies.count,
                            selectedCount: group.currencies.filter(\.isSelected).count,
                            isExpanded: expandedContinents.contains(group.continent.rawValue)
                        ) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if expandedContinents.contains(group.continent.rawValue) {
                                    expandedContinents.remove(group.continent.rawValue)
                                } else {
                                    expandedContinents.insert(group.continent.rawValue)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.inset)
            .overlay {
                if !searchText.isEmpty, groupedCurrencies.isEmpty {
                    Text("No matching currencies").appFont(.body).foregroundStyle(.secondary)
                }
            }
            
            Divider()
            
            // Footer. One close button (Done, above); Esc also closes. Selection is saved
            // as it changes, so closing never rolls anything back.
            HStack {
                Text("\(settingsManager.getSelectedCurrencies().count) currencies selected")
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding()
        }
        .onExitCommand { dismiss() }
        .tint(MoneyColors.tint)
    }
    
    private func selectAll(settingsManager: SettingsManager) {
        let all = settingsManager.getAllCurrencies()
        for currency in all where !currency.isSelected {
            settingsManager.toggleCurrencySelection(currency)
        }
    }
    
    private func deselectAll(settingsManager: SettingsManager) {
        let all = settingsManager.getAllCurrencies()
        for currency in all where currency.isSelected {
            settingsManager.toggleCurrencySelection(currency)
        }
    }
}

// MARK: - Currency Row
struct CurrencyRow: View {
    let currency: Currency
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(currency.flag)
                    .appFont(.title2)
                    .frame(minWidth: 32)
                    .accessibilityHidden(true)
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(currency.code)
                            .appFont(.body, weight: .semibold, design: .monospaced)
                        
                        Text(currency.name)
                            .appFont(.body)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    
                    Text(currency.country)
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                    if CurrencyCatalog.shared.notPricedAtBuild.contains(currency.code) {
                        Text("Rate availability is limited; this currency may be unavailable.")
                            .appFont(.caption).foregroundStyle(MoneyColors.warningText)
                    }
                    if let caveat = CurrencyCatalog.shared[currency.code]?.caveat {
                        Text(caveat).appFont(.caption).foregroundStyle(MoneyColors.warningText).fixedSize(horizontal: false, vertical: true)
                    }
                }
                
                Spacer()
                
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? MoneyColors.tint : Color.secondary)
                    .appFont(.title3)
                    .imageScale(.large)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(currency.code), \(currency.name), \(currency.country)")
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Continent Header
struct ContinentHeader: View {
    let continent: Continent
    let count: Int
    let selectedCount: Int
    let isExpanded: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Text("\(continent.emoji) \(continent.rawValue)")
                    .appFont(.headline)
                
                Text("(\(count))")
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
                
                Spacer()
                
                if selectedCount > 0 {
                    // Accent colour, not the system accent: a red system accent read as an error.
                    Text("\(selectedCount) selected")
                        .appFont(.caption, weight: .medium)
                        .foregroundStyle(MoneyColors.positiveText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(MoneyColors.tint.opacity(0.12))
                        .cornerRadius(4)
                }
                
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(continent.rawValue), \(count) currencies, \(selectedCount) selected")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityHint(isExpanded ? "Hides this region" : "Shows this region")
        .accessibilityAddTraits(.isHeader)
    }
}
