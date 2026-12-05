import Foundation

/// Where a currency sits in the world, used to group the picker.
public enum Continent: String, Codable, Sendable, CaseIterable, Hashable {
    case africa = "Africa"
    case asia = "Asia"
    case europe = "Europe"
    case northAmerica = "North America"
    case southAmerica = "South America"
    case oceania = "Oceania"
    case global = "Global"          // XDR, and metals/crypto priced worldwide
}

/// What kind of thing is being priced. Fiat is the product's reason to exist;
/// the others are opt-in so they don't drown the list.
public enum CurrencyKind: String, Codable, Sendable, Hashable {
    case fiat
    case crypto
    case metal
}

/// Whether a code should be offered to users.
///
/// The upstream data source lists deprecated codes alongside their replacements
/// (`ZWL` next to `ZWG`, `SLL` next to `SLE`), so shipping the raw list would hand
/// people currencies that no longer exist. Status is how the catalog encodes that.
public enum CurrencyStatus: String, Codable, Sendable, Hashable {
    /// Normal, in circulation.
    case active
    /// Withdrawn or redenominated. Hidden unless the user opts in.
    case deprecated
    /// Circulating, but the quoted rate is unlikely to be transactable — pegged,
    /// capital-controlled, or hyperinflating, with a parallel market that can differ
    /// by multiples. Shown with a caveat.
    case restricted
}

/// A currency as the app knows it: identity, presentation, and honesty flags.
public struct Currency: Codable, Sendable, Hashable, Identifiable {
    /// ISO 4217 alphabetic code, uppercased ("UGX").
    public let code: String
    public let name: String
    public let country: String
    public let continent: Continent
    public let symbol: String?

    /// ISO 4217 minor units. **Not always 2** — UGX/JPY/VND are 0, KWD/BHD are 3.
    /// Formatting reads this rather than assuming cents.
    public let decimals: Int

    public let kind: CurrencyKind
    public let status: CurrencyStatus

    /// The code that replaced this one, when `status == .deprecated`.
    public let replacedBy: String?

    /// Why this currency is restricted, shown to the user as a caveat.
    public let caveat: String?

    public var id: String { code }

    public init(
        code: String,
        name: String,
        country: String,
        continent: Continent,
        symbol: String? = nil,
        decimals: Int = 2,
        kind: CurrencyKind = .fiat,
        status: CurrencyStatus = .active,
        replacedBy: String? = nil,
        caveat: String? = nil
    ) {
        self.code = code.uppercased()
        self.name = name
        self.country = country
        self.continent = continent
        self.symbol = symbol
        self.decimals = decimals
        self.kind = kind
        self.status = status
        self.replacedBy = replacedBy
        self.caveat = caveat
    }

    /// True when the currency should appear in the picker by default.
    public var isSelectableByDefault: Bool {
        status != .deprecated && kind == .fiat
    }

    /// Matches a free-text query against code, name, or country, so searching
    /// "Kenya" finds KES and searching "shilling" finds all of them.
    public func matches(_ query: String) -> Bool {
        guard !query.isEmpty else { return true }
        let q = query.folding(options: .diacriticInsensitive, locale: .current).lowercased()
        return code.lowercased().contains(q)
            || name.folding(options: .diacriticInsensitive, locale: .current).lowercased().contains(q)
            || country.folding(options: .diacriticInsensitive, locale: .current).lowercased().contains(q)
    }
}
