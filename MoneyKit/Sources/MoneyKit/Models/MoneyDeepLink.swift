import Foundation

/// Links into the Money app, used by the desktop widget to open the pair it shows.
///
/// Format: `<scheme>://pair/<BASE>-<QUOTE>`, for example `sk-misia-money://pair/USD-UGX`.
/// The scheme is registered in the app's Info.plist (`CFBundleURLTypes`); keep both in step.
public enum MoneyDeepLink {
    /// Long and reverse-DNS-like on purpose, so it cannot clash with another app's scheme.
    public static let scheme = "sk-misia-money"

    public static func pairURL(base: String, quote: String) -> URL? {
        guard isCode(base), isCode(quote) else { return nil }
        return URL(string: "\(scheme)://pair/\(base.uppercased())-\(quote.uppercased())")
    }

    /// The pair a link points to, or nil for anything Money does not understand.
    public static func pair(from url: URL) -> (base: String, quote: String)? {
        guard url.scheme?.lowercased() == scheme, url.host()?.lowercased() == "pair" else { return nil }
        let parts = url.path().trimmingCharacters(in: CharacterSet(charactersIn: "/")).split(separator: "-")
        guard parts.count == 2 else { return nil }
        let base = String(parts[0]).uppercased(), quote = String(parts[1]).uppercased()
        guard isCode(base), isCode(quote) else { return nil }
        return (base, quote)
    }

    private static func isCode(_ value: String) -> Bool {
        value.count == 3 && value.allSatisfy { $0.isASCII && $0.isLetter }
    }
}
