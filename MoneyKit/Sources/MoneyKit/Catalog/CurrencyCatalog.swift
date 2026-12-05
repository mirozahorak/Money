import Foundation

/// The curated set of currencies the app knows about.
///
/// Built by `scripts/build_catalog.py` from authored ISO 4217 metadata cross-referenced
/// against what the provider actually prices, rather than taken from the provider
/// directly — upstream mixes crypto and metals into the same list, lists withdrawn
/// codes beside the codes that replaced them, and carries no decimal information.
public struct CurrencyCatalog: Sendable {
    public let currencies: [Currency]
    private let byCode: [String: Currency]

    /// Currencies upstream had stopped pricing when the catalog was built. Kept in the
    /// catalog deliberately: upstream's coverage shrinks without notice, and a currency
    /// quietly disappearing from the app is worse than one that explains itself.
    public let notPricedAtBuild: Set<String>

    public init(currencies: [Currency], notPricedAtBuild: Set<String> = []) {
        self.currencies = currencies
        self.byCode = Dictionary(uniqueKeysWithValues: currencies.map { ($0.code, $0) })
        self.notPricedAtBuild = notPricedAtBuild
    }

    // MARK: - Lookup

    public subscript(code: String) -> Currency? { byCode[code.uppercased()] }
    public func currency(for code: String) -> Currency? { byCode[code.uppercased()] }
    public func contains(_ code: String) -> Bool { byCode[code.uppercased()] != nil }

    // MARK: - Filtered views

    /// What the picker shows by default: active fiat only — no crypto, no metals, no
    /// withdrawn codes.
    public var selectable: [Currency] {
        currencies.filter { $0.kind == .fiat && $0.status != .deprecated }
    }

    public var deprecated: [Currency] { currencies.filter { $0.status == .deprecated } }
    public var restricted: [Currency] { currencies.filter { $0.status == .restricted } }
    public var metals: [Currency] { currencies.filter { $0.kind == .metal } }

    /// Search across code, name, and country. `includeDeprecated` lets someone who
    /// explicitly looks for "ZWL" still find it, with its replacement attached.
    public func search(_ query: String, includeDeprecated: Bool = false) -> [Currency] {
        let pool = includeDeprecated ? currencies : selectable
        return pool.filter { $0.matches(query) }
    }

    /// Selectable currencies grouped by continent, for the picker's collapsible sections.
    public func groupedByContinent(includeDeprecated: Bool = false) -> [(Continent, [Currency])] {
        let pool = includeDeprecated ? currencies : selectable
        return Continent.allCases.compactMap { continent in
            let matching = pool.filter { $0.continent == continent }
                               .sorted { $0.code < $1.code }
            return matching.isEmpty ? nil : (continent, matching)
        }
    }

    // MARK: - Loading

    private struct Payload: Decodable {
        let version: Int
        let notPricedAtBuild: [String]?
        let currencies: [Currency]
    }

    public enum LoadError: Error {
        case resourceMissing
        case decoding(String)
    }

    public static func load(from data: Data) throws -> CurrencyCatalog {
        do {
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            return CurrencyCatalog(
                currencies: payload.currencies,
                notPricedAtBuild: Set(payload.notPricedAtBuild ?? [])
            )
        } catch {
            throw LoadError.decoding(String(describing: error))
        }
    }

    /// The catalog bundled with the package.
    public static func bundled() throws -> CurrencyCatalog {
        guard let url = Bundle.module.url(forResource: "currencies", withExtension: "json") else {
            throw LoadError.resourceMissing
        }
        return try load(from: Data(contentsOf: url))
    }

    /// Loaded once and shared. Traps on failure by design: the catalog is a compiled-in
    /// resource, so a failure here means a broken build, not a runtime condition worth
    /// degrading for.
    public static let shared: CurrencyCatalog = {
        do { return try bundled() }
        catch { fatalError("Bundled currency catalog failed to load: \(error)") }
    }()
}
