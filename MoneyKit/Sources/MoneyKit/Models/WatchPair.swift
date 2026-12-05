import Foundation

/// A base→quote currency pair the user is watching, e.g. `EUR→UGX`.
///
/// This replaces v1's single global base currency. Making the pair the unit of the
/// app is what allows the same quote currency to be watched against several bases at
/// once — `EUR→UGX` and `USD→UGX` are simply two different pairs, which is the
/// "see UGX against EUR *and* USD" requirement falling out of the data model rather
/// than being special-cased in the UI.
public struct WatchPair: Codable, Sendable, Hashable, Identifiable {
    public let base: String
    public let quote: String

    /// Per-pair amount override. `nil` means "use the dashboard's global amount",
    /// which is what most pairs do; an override matters when reasoning about a
    /// specific transaction in one currency.
    public var amount: Double?

    public var sortOrder: Int
    public var isPinned: Bool

    /// Stable identity independent of ordering, so reordering doesn't churn view identity.
    public var id: String { "\(base)->\(quote)" }

    public init(
        base: String,
        quote: String,
        amount: Double? = nil,
        sortOrder: Int = 0,
        isPinned: Bool = false
    ) {
        self.base = base.uppercased()
        self.quote = quote.uppercased()
        self.amount = amount
        self.sortOrder = sortOrder
        self.isPinned = isPinned
    }

    /// A pair with the same currency on both sides is meaningless (rate is always 1).
    public var isDegenerate: Bool { base == quote }

    /// `USD→UGX` becomes `UGX→USD`.
    public var inverted: WatchPair {
        WatchPair(base: quote, quote: base, amount: amount, sortOrder: sortOrder, isPinned: isPinned)
    }

    public var displayName: String { "\(base)/\(quote)" }
}

extension Array where Element == WatchPair {
    /// Groups pairs by base currency.
    ///
    /// This is the key to the fetch strategy, not just a display concern: the default
    /// provider returns *every* quote for a given base in one response, so all pairs
    /// sharing a base cost exactly one request. Network cost scales with the number of
    /// distinct bases, not the number of pairs — a user watching 40 currencies against
    /// USD and EUR makes two requests, not forty.
    public var groupedByBase: [String: [WatchPair]] {
        Dictionary(grouping: self, by: \.base)
    }

    /// The distinct base currencies that must be fetched to satisfy every pair.
    public var requiredBases: Set<String> {
        Set(map(\.base))
    }

    /// Pinned pairs first, then by explicit sort order, then alphabetically for stability.
    public var displayOrdered: [WatchPair] {
        sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.id < rhs.id
        }
    }
}
