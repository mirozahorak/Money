import Foundation

enum ChartPeriod: Int, CaseIterable, Identifiable {
    case week = 7, month = 30, quarter = 90, halfYear = 180, year = 365
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .week: "1W"
        case .month: "1M"
        case .quarter: "3M"
        case .halfYear: "6M"
        case .year: "1Y"
        }
    }
    /// What VoiceOver and the tooltip say instead of "1W".
    var accessibilityName: String {
        switch self {
        case .week: "1 week"
        case .month: "1 month"
        case .quarter: "3 months"
        case .halfYear: "6 months"
        case .year: "1 year"
        }
    }
}
