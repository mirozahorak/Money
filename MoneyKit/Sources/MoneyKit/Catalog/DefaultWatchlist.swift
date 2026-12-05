import Foundation

/// The watchlist a new user starts with: the main world currencies plus a few that
/// matter in the user's own region, never the user's own currency.
///
/// Policy: up to `limit` codes. USD, EUR and GBP first, then the region's neighbours,
/// then JPY, CHF and CNY to fill the list. Regions not in the table get the global list.
public enum DefaultWatchlist {
    static let leading = ["USD", "EUR", "GBP"]
    static let filling = ["JPY", "CHF", "CNY", "CAD", "AUD"]

    /// Neighbouring or commonly needed currencies, by ISO 3166 region code.
    static let neighbours: [String: [String]] = {
        var table: [String: [String]] = [:]
        func add(_ regions: [String], _ codes: [String]) { for region in regions { table[region] = codes } }
        add(["SK", "CZ", "PL", "HU", "AT", "SI", "HR"], ["CZK", "PLN", "HUF"])
        add(["DE", "FR", "NL", "BE", "LU", "IT", "ES", "PT", "IE", "GR"], ["CHF", "PLN", "SEK"])
        add(["CH", "LI"], ["EUR", "USD", "GBP"])
        add(["SE", "NO", "DK", "FI", "IS"], ["SEK", "NOK", "DKK"])
        add(["GB"], ["CHF", "SEK"])
        add(["RO", "BG", "RS", "MD"], ["RON", "BGN", "HUF"])
        add(["UA"], ["PLN", "CZK"])
        add(["US"], ["CAD", "MXN"])
        add(["CA"], ["MXN"])
        add(["MX"], ["CAD"])
        add(["BR", "AR", "CL", "CO", "PE", "UY", "PY", "BO", "EC"], ["BRL", "MXN", "CLP", "COP"])
        add(["CN", "HK", "TW", "KR", "JP", "MO"], ["CNY", "HKD", "KRW"])
        add(["SG", "MY", "TH", "ID", "PH", "VN"], ["SGD", "MYR", "THB"])
        add(["IN", "PK", "BD", "LK", "NP"], ["INR", "AED"])
        add(["AU", "NZ"], ["AUD", "NZD"])
        add(["AE", "SA", "QA", "KW", "BH", "OM"], ["AED", "SAR", "INR"])
        add(["IL"], ["ILS"])
        add(["TR"], ["TRY"])
        add(["KE", "UG", "TZ", "RW", "BI", "SS"], ["KES", "UGX", "TZS"])
        add(["ZA", "BW", "NA", "LS", "SZ", "ZW", "ZM", "MZ"], ["ZAR", "BWP"])
        add(["NG", "GH", "SN", "CI", "BJ", "TG", "BF", "ML", "NE"], ["NGN", "GHS", "XOF"])
        add(["CD", "CG", "CM", "GA", "TD", "CF"], ["XAF"])
        return table
    }()

    /// - Parameters:
    ///   - region: ISO 3166 region code, usually `Locale.current.region?.identifier`.
    ///   - excluding: codes to leave out, such as the user's base and local currency.
    ///   - available: codes Money can show; anything else is skipped.
    public static func suggested(region: String?, excluding: Set<String>, available: Set<String>,
                                 limit: Int = 5) -> [String] {
        let skip = Set(excluding.map { $0.uppercased() })
        let regional = region.flatMap { neighbours[$0.uppercased()] } ?? []
        var result: [String] = []
        for code in leading + regional + filling
        where !skip.contains(code) && available.contains(code) && !result.contains(code) {
            result.append(code)
            if result.count == limit { break }
        }
        return result
    }
}
