import Foundation

/// Formats amounts and rates using each currency's own ISO 4217 minor units.
///
/// v1 assumed two decimals everywhere, which renders "USh 3,664.44" for a currency with
/// no subunit and hides real precision on KWD (3 places). The catalog carries the
/// correct value; this reads it.
public struct CurrencyFormatter: Sendable {
    private let catalog: CurrencyCatalog
    private let locale: Locale

    public init(catalog: CurrencyCatalog = .shared, locale: Locale = .current) {
        self.catalog = catalog
        self.locale = locale
    }

    /// Formats an amount in its currency, e.g. `3,664` for UGX, `12.345` for KWD.
    /// `withCode` appends the ISO code, which matters because many currencies share
    /// symbols ("$" alone is ambiguous across a dozen countries this app covers).
    public func amount(_ value: Double, in code: String, withCode: Bool = false) -> String {
        guard value.isFinite else { return "—" }
        let digits = catalog.currency(for: code)?.decimals ?? 2
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        formatter.usesGroupingSeparator = true
        // Explicit: NumberFormatter defaults to banker's rounding, which renders
        // 15000.5 JPY as "15,000". Money is conventionally rounded half away from zero,
        // and readers reasonably expect .5 to round up.
        formatter.roundingMode = .halfUp

        let number = formatter.string(from: NSNumber(value: value)) ?? String(value)
        return withCode ? "\(number) \(code.uppercased())" : number
    }

    /// Formats an exchange rate.
    ///
    /// Rates need different treatment from amounts: the significant digits are wherever
    /// the number happens to sit. A rate can be 3664.44 (UGX per USD) or 0.0000163 (BTC
    /// per USD), and formatting the latter with the quote currency's 2 decimals would
    /// render it as "0.00" — technically consistent and completely useless. So precision
    /// follows magnitude instead.
    public func rate(_ value: Double, quote: String? = nil) -> String {
        guard value.isFinite else { return "—" }
        if value != 0, abs(value) < 0.00000001 {
            let formatter = NumberFormatter()
            formatter.locale = locale
            formatter.numberStyle = .scientific
            formatter.maximumFractionDigits = 6
            return formatter.string(from: NSNumber(value: value)) ?? "—"
        }
        let digits: Int
        switch abs(value) {
        case 0:            digits = 2
        case ..<0.0001:    digits = 8
        case ..<0.01:      digits = 6
        case ..<1:         digits = 4
        case ..<100:       digits = 4
        case ..<10_000:    digits = 2
        default:           digits = 2
        }

        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Formats a percentage with an explicit sign, e.g. `+2.3%`.
    public func percent(_ value: Double, decimals: Int = 2) -> String {
        guard value.isFinite else { return "—" }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        formatter.positivePrefix = "+"
        let number = formatter.string(from: NSNumber(value: value)) ?? String(value)
        return "\(number)%"
    }

    /// A converted amount ready to display, e.g. `USh 3,664` or `3,664 UGX`.
    public func converted(_ value: Double, in code: String) -> String {
        let currency = catalog.currency(for: code)
        let number = amount(value, in: code)
        if let symbol = currency?.symbol, !symbol.isEmpty {
            return "\(symbol) \(number)"
        }
        return "\(number) \(code.uppercased())"
    }
}
