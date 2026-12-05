import Foundation

/// What ⌘Q does while Money is a full app. Stored in `UserDefaults` under `defaultsKey`; set from the
/// quit prompt's "Don't ask again" or Settings ▸ Menu Bar & Widget.
enum QuitBehavior: String, CaseIterable, Identifiable {
    case ask, keepMenuBar, quit
    var id: String { rawValue }
    static let defaultsKey = "quitBehavior"
    static var current: QuitBehavior {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(QuitBehavior.init(rawValue:)) ?? .ask
    }
    var title: String {
        switch self {
        case .ask: "Ask Every Time"
        case .keepMenuBar: "Keep Money in the Menu Bar"
        case .quit: "Quit Money Completely"
        }
    }
}
