//
//  SettingsView.swift
//  money
//

import SwiftUI
import SwiftData
import MoneyKit

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(DashboardViewModel.self) private var viewModel
    @AppStorage("menuBarOnly") private var menuBarOnly = false
    @AppStorage("menuBarCurrencyCode") private var menuBarCurrencyCode = ""
    @AppStorage(CurrencyProviders.communityEnabledKey) private var communityEnabled = false
    @AppStorage(QuitBehavior.defaultsKey) private var quitBehavior = QuitBehavior.ask
    
    @State private var settingsManager: SettingsManager?
    @State private var showingClearCacheConfirmation = false
    @State private var showingTestResults = false
    @State private var providerStatus: [String: Bool] = [:]
    @State private var isTestingProviders = false
    @State private var apiKeyInput: String = ""
    @State private var exchangeRatesApiIOKeyInput: String = ""
    @State private var exchangeRateAPIcomKeyInput: String = ""
    @State private var archiveURLInput: String = ""
    @State private var testResultsMessage = ""
    @State private var savedRateCount = 0
    @State private var savedHistoryCount = 0
    @AppStorage("settingsTab") private var selectedTab = SettingsTab.general
    @AppStorage(TextSize.defaultsKey) private var textSize = TextSize.standard
    @Environment(\.openWindow) private var openWindow
    
    var body: some View {
        Group {
            if let settingsManager = settingsManager {
                mainContent(settingsManager: settingsManager)
            } else {
                ProgressView("Loading…")
                    .onAppear {
                        let manager = viewModel.settingsManager
                        settingsManager = manager
                    }
            }
        }
        .frame(width: 540)
        .frame(minHeight: 420)
    }
    
    /// Standard Mac settings: one tab per area, closed with the window's close button.
    private func mainContent(settingsManager: SettingsManager) -> some View {
        TabView(selection: $selectedTab) {
            Form { generalSection(settingsManager: settingsManager) }
                .formStyle(.grouped)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            Form { menuBarSection }
                .formStyle(.grouped)
                .tabItem { Label("Menu Bar & Widget", systemImage: "menubar.rectangle") }
                .tag(SettingsTab.menuBar)
            Form {
                dataSection(settingsManager: settingsManager)
                communitySection
                if let error = settingsManager.credentialError ?? settingsManager.storageError {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(MoneyColors.warningText) }
                }
            }
                .formStyle(.grouped)
                .tabItem { Label("Data", systemImage: "externaldrive") }
                .tag(SettingsTab.data)
            Form { aboutSection }
                .formStyle(.grouped)
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(SettingsTab.about)
        }
        .alert("Clear Cache?", isPresented: $showingClearCacheConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Clear", role: .destructive) {
                clearCache()
            }
        } message: {
            Text("This removes saved rates and history from Money and its widget. Your watchlist and settings are kept. Use Refresh to load rates again.")
        }
        .alert("Provider Test Results", isPresented: $showingTestResults) {
            Button("OK") { }
        } message: {
            Text(testResultsMessage)
        }
    }
    
    // MARK: - Sections
    
    private func generalSection(settingsManager: SettingsManager) -> some View {
        Section("General") {
            // Base Currency
            Picker("Base Currency", selection: Binding(
                get: { settingsManager.baseCurrency },
                set: { settingsManager.setBaseCurrency($0) }
            )) {
                ForEach(Currency.choices.sorted(by: { $0.code < $1.code })) { currency in
                    Text(currency.menuTitle).tag(currency.code)
                }
            }
            .help("Other currencies are shown per 1 unit of this currency.")
            
            // Default Amount
            HStack {
                Text("Default Amount")
                Spacer()
                TextField("Amount", value: Binding(
                    get: { settingsManager.defaultAmount },
                    set: { settingsManager.setDefaultAmount($0) }
                ), format: .number)
                    .labelsHidden()
                    .accessibilityLabel("Default conversion amount")
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                    .multilineTextAlignment(.trailing)
            }
            
            // Graph Range
            Picker("Graph Range", selection: Binding(
                get: { settingsManager.graphRange },
                set: { settingsManager.setGraphRange($0) }
            )) {
                Text("7 days").tag(7)
                Text("30 days").tag(30)
                Text("90 days").tag(90)
                Text("6 months").tag(180)
                Text("1 year").tag(365)
            }
            
            // Refresh Interval
            Picker("Refresh Interval", selection: Binding(
                get: { settingsManager.refreshInterval },
                set: {
                    settingsManager.setRefreshInterval($0)
                    NotificationCenter.default.post(name: .refreshIntervalChanged, object: nil)
                }
            )) {
                ForEach(RefreshInterval.allCases) { interval in
                    Text(interval.rawValue).tag(interval)
                }
            }

            Picker("Text Size", selection: $textSize) {
                ForEach(TextSize.allCases) { size in
                    Text(size.title).tag(size)
                }
            }
            Text("Changes the text in the dashboard, the menu bar panel and the currency list.")
                .appFont(.caption).foregroundStyle(.secondary)
        }
    }
    
    @ViewBuilder private var menuBarSection: some View {
        Section("Menu Bar") {
            Toggle("Start in the menu bar only", isOn: $menuBarOnly)
            Text("Money opens without its window and Dock icon. Opening the dashboard adds Money to the Dock and ⌘-Tab until you quit it.")
                .appFont(.caption).foregroundStyle(.secondary)
            Picker("When you quit Money", selection: $quitBehavior) {
                ForEach(QuitBehavior.allCases) { Text($0.title).tag($0) }
            }
            Text("Quitting from the menu bar panel always quits completely.")
                .appFont(.caption).foregroundStyle(.secondary)
            Picker("Show rate in menu bar", selection: $menuBarCurrencyCode) {
                Text("Icon only").tag("")
                ForEach(viewModel.selectedCurrencies, id: \.code) { Text($0.code).tag($0.code) }
            }
            Button("Open Dashboard") { AppWindows.shared?.showDashboard() }
        }
        Section("Desktop Widget") {
            Text("Right-click the desktop, choose Edit Widgets, then search for Money. The widget shows the rates Money last saved; open Money to update them. Click the widget to open that pair in Money.")
                .appFont(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func dataSection(settingsManager: SettingsManager) -> some View {
        Section("Data") {
            // API Provider
            Picker("API Provider", selection: Binding(
                get: { settingsManager.selectedProviderId },
                set: { newProviderId in
                    settingsManager.setSelectedProvider(newProviderId)
                }
            )) {
                ForEach(CurrencyProviders.all(exchangeRateHostApiKey: settingsManager.exchangeRateHostApiKey,
                                             exchangeRatesApiIOKey: settingsManager.exchangeRatesApiIOKey,
                                             exchangeRateAPIcomKey: settingsManager.exchangeRateAPIcomKey), id: \.id) { provider in
                    let status = providerStatus[provider.id]
                    let statusIcon = status == nil ? "" : (status == true ? "●" : "○")
                    let statusColor = status == true ? Color.green : Color.red
                    
                    HStack {
                        Text(provider.name)
                        if !statusIcon.isEmpty {
                            Text(statusIcon)
                                .foregroundStyle(statusColor)
                        }
                    }
                    .tag(provider.id)
                }
            }
            
            // Provider info
            if let provider = CurrencyProviders.get(
                byId: settingsManager.selectedProviderId,
                exchangeRateHostApiKey: settingsManager.exchangeRateHostApiKey,
                exchangeRatesApiIOKey: settingsManager.exchangeRatesApiIOKey,
                exchangeRateAPIcomKey: settingsManager.exchangeRateAPIcomKey
            ) {
                Text(provider.description)
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Private currency archive")
            HStack {
                TextField("Archive URL", text: $archiveURLInput, prompt: Text(verbatim: "https://your-server.example/v2"))
                    .labelsHidden()
                    .accessibilityLabel("Private currency archive URL")
                    .textFieldStyle(.roundedBorder)
                Button("Apply") {
                    let normalized = CurrencyProviders.normalizedArchiveURL(archiveURLInput) ?? ""
                    UserDefaults.standard.set(normalized.isEmpty ? nil : normalized,
                                              forKey: CurrencyProviders.archiveURLDefaultsKey)
                    settingsManager.savePreferences()
                }
                .disabled(!isValidArchiveURL(archiveURLInput))
            }
            Text("Leave blank to use public Frankfurter. A custom server must be trusted and end in /v2. It supplies rates and can see your IP address and requested currencies. Local HTTP is allowed only for loopback addresses.")
                .appFont(.caption)
                .foregroundStyle(.secondary)
            
            // API Key inputs based on selected provider
            Group {
                // ExchangeRate.host API Key
                if settingsManager.selectedProviderId == "exchangerate.host" {
                    apiKeySection(
                        title: "ExchangeRate.host API Key",
                        link: "exchangerate.host",
                        linkText: "Get your free API key from exchangerate.host",
                        input: $apiKeyInput,
                        currentValue: settingsManager.exchangeRateHostApiKey,
                        onSave: { settingsManager.setExchangeRateHostApiKey(apiKeyInput.isEmpty ? nil : apiKeyInput) }
                    )
                }
                
                // ExchangeRatesAPI.io API Key
                if settingsManager.selectedProviderId == "exchangeratesapi.io" {
                    apiKeySection(
                        title: "ExchangeRatesAPI.io Key",
                        link: "apilayer.com/marketplace/exchangerates_data-api",
                        linkText: "Get your API key from apilayer.com",
                        input: $exchangeRatesApiIOKeyInput,
                        currentValue: settingsManager.exchangeRatesApiIOKey,
                        onSave: { settingsManager.setExchangeRatesApiIOKey(exchangeRatesApiIOKeyInput.isEmpty ? nil : exchangeRatesApiIOKeyInput) }
                    )
                }
                
                // ExchangeRate-API.com API Key
                if settingsManager.selectedProviderId == "exchangerate-api.com" {
                    apiKeySection(
                        title: "ExchangeRate-API.com Key",
                        link: "exchangerate-api.com",
                        linkText: "Get your API key from exchangerate-api.com",
                        input: $exchangeRateAPIcomKeyInput,
                        currentValue: settingsManager.exchangeRateAPIcomKey,
                        onSave: { settingsManager.setExchangeRateAPIcomKey(exchangeRateAPIcomKeyInput.isEmpty ? nil : exchangeRateAPIcomKeyInput) }
                    )
                }
            }
            .onAppear {
                apiKeyInput = settingsManager.exchangeRateHostApiKey ?? ""
                exchangeRatesApiIOKeyInput = settingsManager.exchangeRatesApiIOKey ?? ""
                exchangeRateAPIcomKeyInput = settingsManager.exchangeRateAPIcomKey ?? ""
                archiveURLInput = UserDefaults.standard.string(forKey: CurrencyProviders.archiveURLDefaultsKey) ?? ""
            }
            
            // Auto Fallback
            Toggle("Auto-fallback on failure", isOn: Binding(
                get: { settingsManager.enableAutoFallback },
                set: { settingsManager.setEnableAutoFallback($0) }
            ))
            
            // Caching
            Toggle("Enable caching", isOn: Binding(
                get: { settingsManager.enableCaching },
                set: { settingsManager.setEnableCaching($0) }
            ))
            
            // Test providers button
            Button {
                testProviders()
            } label: {
                HStack {
                    Text("Test Providers")
                    if isTestingProviders {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.leading, 8)
                    }
                }
            }
            .disabled(isTestingProviders)
            .help("Sends a live request to every provider, including the ones that use your API keys.")
            
            // Clear cache
            Text("API keys are saved in macOS Keychain. Turning off caching stops new rate-cache writes; use Clear Cache to remove saved rates. Daily history older than about 13 months is removed automatically.")
                .appFont(.caption).foregroundStyle(.secondary)
            LabeledContent("Saved data") {
                Text("\(savedRateCount) latest rates · \(savedHistoryCount) history points")
                    .monospacedDigit()
            }
            .onAppear(perform: updateCacheSummary)
            Button("Clear Cache", role: .destructive) {
                showingClearCacheConfirmation = true
            }
            .disabled(savedRateCount == 0 && savedHistoryCount == 0)
        }
    }

    @ViewBuilder private var communitySection: some View {
        Section("Community Rates") {
            Toggle("Use community rates for currencies the main sources lack", isOn: $communityEnabled)
                .onChange(of: communityEnabled) { _, _ in viewModel.communitySettingChanged() }
            Text("The Community Currency API is a free feed run by volunteers. It covers about 300 currencies, with less certain sources than the main ones. Money never uses it automatically: when this is on and a watchlist currency has no rate from the main sources, the dashboard and menu bar offer a Load button. One load is up to \(CommunityRates.requestBudget) small requests and is allowed once a day.")
                .appFont(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if communityEnabled {
                LabeledContent("Currencies to fill") {
                    Text(viewModel.communityCandidates.isEmpty ? "None" : viewModel.communityCandidates.joined(separator: ", "))
                }
                LabeledContent("Last load") {
                    Text(viewModel.communityLastLoad.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never")
                }
                if !viewModel.communityCandidates.isEmpty {
                    Button(viewModel.canLoadCommunityToday ? "Load Community Rates" : "Loaded Today") {
                        Task { await viewModel.loadCommunityRates() }
                    }
                    .disabled(!viewModel.canLoadCommunityToday || viewModel.isLoadingCommunity)
                }
            }
            Link("About the Community Currency API", destination: URL(string: "https://github.com/fawazahmed0/exchange-api")!)
                .appFont(.caption)
        }
    }

    private func isValidArchiveURL(_ value: String) -> Bool {
        value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || CurrencyProviders.normalizedArchiveURL(value) != nil
    }
    
    @ViewBuilder private var aboutSection: some View {
        Section("About") {
            HStack {
                Text("Version")
                Spacer()
                Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                    .foregroundStyle(.secondary)
            }
            
            LabeledContent("Data Source", value: viewModel.sourceName(viewModel.settingsManager.selectedProviderId))
            Button("Show Welcome Screen") {
                viewModel.isShowingWelcome = true
                AppWindows.shared?.showDashboard()
            }
        }
        Section("Money Is Free and Open Source") {
            Text("No account, no ads, no analytics. Rates are fetched directly from the source you choose; nothing else leaves your Mac.")
                .appFont(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("About Money…") { openWindow(id: "about") }
            Link("More Apps by This Developer…", destination: ProjectLinks.moreApps)
            if let repository = ProjectLinks.repository {
                Link("Source Code and Issues", destination: repository)
            }
        }
    }
    
    // MARK: - Actions
    
    private func testProviders() {
        isTestingProviders = true
        providerStatus = [:]
        
        Task {
            var results: [(name: String, id: String, isAvailable: Bool, duration: TimeInterval)] = []
            
            await withTaskGroup(of: (name: String, id: String, isAvailable: Bool, duration: TimeInterval).self) { group in
                for provider in CurrencyProviders.all(
                    exchangeRateHostApiKey: settingsManager?.exchangeRateHostApiKey,
                    exchangeRatesApiIOKey: settingsManager?.exchangeRatesApiIOKey,
                    exchangeRateAPIcomKey: settingsManager?.exchangeRateAPIcomKey
                ) {
                    group.addTask { @MainActor in
                        let startTime = Date()
                        let isAvailable = await provider.isAvailable()
                        let duration = Date().timeIntervalSince(startTime)
                        return (name: provider.name, id: provider.id, isAvailable: isAvailable, duration: duration)
                    }
                }
                
                for await result in group {
                    providerStatus[result.id] = result.isAvailable
                    results.append(result)
                }
            }
            
            // Build results message
            let availableCount = results.filter { $0.isAvailable }.count
            let totalCount = results.count
            
            var message = "Tested \(totalCount) providers:\n\n"
            for result in results.sorted(by: { $0.name < $1.name }) {
                let status = result.isAvailable ? "✅" : "❌"
                let statusText = result.isAvailable ? "OK" : "Failed"
                message += "\(status) \(result.name): \(statusText) (\(String(format: "%.2f", result.duration))s)\n"
            }
            message += "\n\(availableCount)/\(totalCount) providers available"
            
            testResultsMessage = message
            showingTestResults = true
            isTestingProviders = false
        }
    }
    
    // MARK: - Helper Views
    
    private func apiKeySection(
        title: String,
        link: String,
        linkText: String,
        input: Binding<String>,
        currentValue: String?,
        onSave: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SecureField(title, text: input)
                    .textFieldStyle(.roundedBorder)
                
                Button("Save") {
                    onSave()
                }
                .buttonStyle(.borderedProminent)
                .disabled(input.wrappedValue == (currentValue ?? ""))
            }
            
            Link(destination: URL(string: "https://\(link)")!) {
                Text(linkText)
                    .appFont(.caption)
            }
        }
    }
    
    private func clearCache() {
        Task {
            await viewModel.clearCache()
            updateCacheSummary()
        }
    }

    private func updateCacheSummary() {
        (savedRateCount, savedHistoryCount) = viewModel.cacheSummary()
    }
}

enum SettingsTab: String {
    case general, menuBar, data, about
}
