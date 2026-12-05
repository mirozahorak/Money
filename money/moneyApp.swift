import SwiftUI
import SwiftData
import MoneyKit

@MainActor
final class AppWindows {
    static var shared: AppWindows?
    let container: ModelContainer
    let viewModel: DashboardViewModel
    private var dashboard: NSWindow?

    init(container: ModelContainer, viewModel: DashboardViewModel) {
        self.container = container
        self.viewModel = viewModel
    }
    /// "Start in the menu bar only": launch without the dashboard and the Dock icon.
    var menuBarOnly: Bool { UserDefaults.standard.bool(forKey: "menuBarOnly") }

    /// Launch: the full app with the dashboard, or only the menu bar item.
    func applyLaunchMode() {
        if menuBarOnly { NSApp.setActivationPolicy(.accessory) }
        else { showDashboard() }
    }

    /// The dashboard is a normal app window: while Money shows it, Money has a Dock icon,
    /// a menu bar and a place in ⌘-Tab. It stays that way after the window closes, until
    /// the user quits the app (and chooses whether the menu bar item stays).
    private func becomeRegularApp() {
        guard NSApp.activationPolicy() != .regular else { return }
        NSApp.setActivationPolicy(.regular)
    }

    /// Leaves only the menu bar item: closes Money's windows and removes the Dock icon.
    func keepOnlyInMenuBar() {
        for window in NSApp.windows where window.isVisible && window.styleMask.contains(.titled) && !(window is NSPanel) {
            window.close()
        }
        NSApp.setActivationPolicy(.accessory)
    }

    /// Set by the menu bar panel's Quit button, which always quits everything.
    var quitsWithoutAsking = false

    func showDashboard() {
        becomeRegularApp()
        if dashboard == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1020, height: 740),
                styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "Money"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ContentView(viewModel: viewModel)
                .environment(viewModel).modelContainer(container).appTextScale())
            window.minSize = NSSize(width: 760, height: 660)
            if !window.setFrameUsingName("MoneyDashboard") { window.center() }
            window.setFrameAutosaveName("MoneyDashboard")
            dashboard = window
        }
        dashboard?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        viewModel.refreshIfOutdated()
    }

    /// Help ▸ Welcome to Money and Settings ▸ Show Welcome Screen.
    func showWelcome() {
        viewModel.isShowingWelcome = true
        showDashboard()
    }

    /// A click on the desktop widget: show the dashboard on that pair, in either mode.
    func open(_ url: URL) {
        guard let pair = MoneyDeepLink.pair(from: url) else { return }
        showDashboard()
        viewModel.openPair(base: pair.base, quote: pair.quote)
    }

}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) { AppWindows.shared?.applyLaunchMode() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// ⌘Q in the full app asks whether the menu bar item should stay, like other apps
    /// that have both. Logout, restart and shutdown, the menu bar panel's Quit button,
    /// and quitting while Money is only in the menu bar always quit.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let windows = AppWindows.shared, !windows.quitsWithoutAsking,
              NSApp.activationPolicy() == .regular, !Self.isSystemQuit else { return .terminateNow }
        switch QuitBehavior.current {
        case .quit: return .terminateNow
        case .keepMenuBar:
            windows.keepOnlyInMenuBar()
            return .terminateCancel
        case .ask: break
        }
        let alert = NSAlert()
        alert.messageText = "Quit Money completely?"
        alert.informativeText = "Money can stay in the menu bar without its window and Dock icon, so your rates are still one click away."
        alert.addButton(withTitle: "Quit Completely")
        alert.addButton(withTitle: "Keep in Menu Bar")
        alert.addButton(withTitle: "Cancel")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don't ask again"
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        let remember = alert.suppressionButton?.state == .on
        switch response {
        case .alertFirstButtonReturn:
            if remember { UserDefaults.standard.set(QuitBehavior.quit.rawValue, forKey: QuitBehavior.defaultsKey) }
            return .terminateNow
        case .alertSecondButtonReturn:
            if remember { UserDefaults.standard.set(QuitBehavior.keepMenuBar.rawValue, forKey: QuitBehavior.defaultsKey) }
            windows.keepOnlyInMenuBar()
            return .terminateCancel
        default:
            return .terminateCancel
        }
    }

    /// A quit Apple event that carries a reason comes from logout, restart or shutdown.
    private static var isSystemQuit: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventClass == kCoreEventClass, event.eventID == kAEQuitApplication else { return false }
        return event.attributeDescriptor(forKeyword: kAEQuitReason) != nil
    }

    /// Widget links (`sk-misia-money://pair/USD-UGX`), registered in money/Info.plist.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { AppWindows.shared?.open(url) }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if AppWindows.shared?.menuBarOnly == false { AppWindows.shared?.showDashboard() }
        return true
    }
}

@main
struct moneyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    let modelContainer: ModelContainer
    @State private var viewModel: DashboardViewModel
    @Environment(\.openWindow) private var openWindow

    init() {
        let container: ModelContainer
        var storageWarning: String?
        do {
            container = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self)
        } catch {
            Logger.error("Persistent store unavailable, using session storage")
            storageWarning = "Temporary session: Money could not open saved data. Changes will not survive quitting. Your existing store has been preserved."
            do {
                container = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
                    configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            } catch { fatalError("Cannot initialize session storage: \(error)") }
        }
        modelContainer = container
        let settings = SettingsManager(modelContainer: container)
        // Preserve keys and paid-provider choices; move the old keyless default to v2.
        if !UserDefaults.standard.bool(forKey: "didMigrateFrankfurterV2") {
            if settings.selectedProviderId == "frankfurter.app"
                || (settings.selectedProviderId == "exchangerate.host" && (settings.exchangeRateHostApiKey?.isEmpty ?? true)) {
                settings.setSelectedProvider("frankfurter.v2")
            }
            UserDefaults.standard.set(true, forKey: "didMigrateFrankfurterV2")
        }
        let cache = CacheManager(modelContainer: container)
        let service = CurrencyAPIService(cacheManager: cache)
        let vm = DashboardViewModel(apiService: service, cacheManager: cache, settingsManager: settings, storageWarning: storageWarning)
        _viewModel = State(initialValue: vm)
        AppWindows.shared = AppWindows(container: container, viewModel: vm)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(viewModel: viewModel)
                .environment(viewModel).modelContainer(modelContainer)
                .appTextScale()
        } label: {
            MenuBarLabel(viewModel: viewModel)
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView().environment(viewModel).modelContainer(modelContainer)
                .appTextScale()
        }
        .commands {
            CommandGroup(before: .windowList) {
                Button("Money Dashboard") { AppWindows.shared?.showDashboard() }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
            }
            // There is no Help book; the default item only says help is unavailable.
            CommandGroup(replacing: .help) {
                Button("Welcome to Money") { AppWindows.shared?.showWelcome() }
                if let repository = ProjectLinks.repository {
                    Divider()
                    Link("Money on GitHub", destination: repository)
                    if let issues = ProjectLinks.issues { Link("Report an Issue…", destination: issues) }
                }
                Divider()
                Link("More Apps by This Developer…", destination: ProjectLinks.moreApps)
            }
            // Our About window adds links and the developer's other apps to the standard panel.
            CommandGroup(replacing: .appInfo) {
                Button("About Money") { showAbout() }
            }
        }

        Window("About Money", id: "about") {
            AboutView().appTextScale()
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultPosition(.center)
        .restorationBehavior(.disabled)
        .commandsRemoved()
        // Widget links go to the app delegate, never to this window.
        .handlesExternalEvents(matching: [])
    }

    private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "about")
    }
}

extension Notification.Name {
    static let refreshRates = Notification.Name("refreshRates")
    static let refreshIntervalChanged = Notification.Name("refreshIntervalChanged")
    static let showCurrencySelector = Notification.Name("showCurrencySelector")
    static let showSettings = Notification.Name("showSettings")
    static let preferencesChanged = Notification.Name("preferencesChanged")
}
