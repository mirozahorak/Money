import Foundation

/// Chooses which provider serves a given request, and in what order to fall back.
///
/// The rule that matters: **prefer the institutional source where it applies, and the
/// breadth source everywhere else.** For EUR→USD that means official ECB rates; for
/// EUR→UGX, where ECB publishes nothing, it means the community aggregate. Users get
/// the best available number for each pair rather than one source's compromise for all
/// of them, and `Rate.authority` carries which they got through to the UI.
///
/// Ordering is derived from declared `capabilities`, so adding a provider means adding
/// it to the list — not editing branching logic here.
public struct ProviderSelector: Sendable {
    public let providers: [any RateProvider]

    /// Default stack: breadth first (it can serve almost anything), with the ECB tier
    /// promoted per-request when the pair falls inside its 29 currencies.
    public static func standard(session: URLSession = .shared) -> ProviderSelector {
        ProviderSelector(providers: [
            JSDelivrProvider(session: session),
            FrankfurterProvider(session: session),
            OpenERAPIProvider(session: session),
        ])
    }

    public init(providers: [any RateProvider]) {
        self.providers = providers
    }

    /// Providers able to price this pair, best first.
    ///
    /// Institutional sources sort ahead of aggregates; providers that cannot price the
    /// pair at all are dropped rather than ordered last, so a caller walking this list
    /// never wastes a request that is certain to fail.
    public func providersForLatest(base: String, quote: String) -> [any RateProvider] {
        providers
            .filter { $0.canPrice(base: base, quote: quote) }
            .sorted { lhs, rhs in
                rank(lhs.capabilities.authority) < rank(rhs.capabilities.authority)
            }
    }

    /// Providers able to serve history for this pair, best first.
    ///
    /// Filters on `supportsHistorical`, which is why the latest-only fallback is never
    /// asked for charts.
    public func providersForHistory(base: String, quote: String) -> [any RateProvider] {
        providers
            .filter { $0.capabilities.supportsHistorical }
            .filter { $0.canPrice(base: base, quote: quote) }
            .sorted { lhs, rhs in
                rank(lhs.capabilities.authority) < rank(rhs.capabilities.authority)
            }
    }

    /// Fetches all rates for `base`, trying providers in order until one succeeds.
    ///
    /// One request per base returns every quote, so callers should fetch per base and
    /// filter locally rather than fetching per pair.
    ///
    /// - Note: this returns whatever the breadth provider gave, so every rate carries
    ///   `.aggregate` authority — including majors the ECB also publishes. Upgrading
    ///   those individual pairs means additionally fetching the institutional provider
    ///   and merging with `bestRate(from:)`. That belongs to the refresh coordinator
    ///   (Phase 3), which can decide whether the extra request is worth it; doing it
    ///   here would make a single-base fetch silently issue two requests.
    public func fetchLatest(base: String) async throws -> [Rate] {
        var lastError: Error = RateProviderError.network("no provider available")
        for provider in providers.sorted(by: { rank($0.capabilities.authority) > rank($1.capabilities.authority) }) {
            // Breadth first here, deliberately: this call is "everything for this base",
            // which only the wide providers can satisfy. Per-pair authority preference
            // is applied by `bestRate(from:)` once the responses are in.
            guard provider.canPrice(base: base, quote: base) || provider.supportedCurrencies.isEmpty
                    || provider.supportedCurrencies.contains(base.uppercased()) else { continue }
            do {
                return try await provider.fetchLatest(base: base)
            } catch {
                lastError = error
                continue
            }
        }
        throw lastError
    }

    /// Fetches history, trying providers in order until one succeeds.
    public func fetchHistorical(
        base: String, quote: String, from: Date, to: Date
    ) async throws -> RateSeries {
        var lastError: Error = RateProviderError.historicalUnavailable
        for provider in providersForHistory(base: base, quote: quote) {
            do {
                return try await provider.fetchHistorical(base: base, quote: quote, from: from, to: to)
            } catch {
                lastError = error
                continue
            }
        }
        throw lastError
    }

    /// Picks the most authoritative rate for a pair from several providers' results.
    public func bestRate(from rates: [Rate]) -> Rate? {
        rates.min { lhs, rhs in
            if lhs.authority != rhs.authority {
                return rank(lhs.authority) < rank(rhs.authority)
            }
            return lhs.date > rhs.date   // tie-break on freshness
        }
    }

    private func rank(_ authority: RateAuthority) -> Int {
        switch authority {
        case .institutional: 0
        case .aggregate: 1
        }
    }
}
