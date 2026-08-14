//
//  SubscriptionProductInfo.swift
//  Pixfin
//
//  Created by Rokas on 18/06/2026.
//

import Foundation

/// The display metadata the paywall needs for one purchasable plan, sourced
/// from StoreKit at runtime. Transient (fetched fresh on each paywall load,
/// never persisted), so it is intentionally not `Codable`.
public struct SubscriptionProductInfo: Hashable, Sendable, Identifiable {

    public let plan: SubscriptionPlan

    /// StoreKit's localized, currency-formatted price — e.g. `"$4.99"` in the
    /// US storefront, `"5,99 €"` in the Eurozone. Comes straight from
    /// `Product.displayPrice`; never composed by hand, so it always matches the
    /// buyer's storefront currency and locale rather than a baked-in figure.
    public let displayPrice: String

    /// The same price as a number, for analytics. `displayPrice` is a formatted
    /// string in the buyer's locale — `"5,99 €"` — so it can be rendered but not
    /// summed; parsing it back would mean undoing a locale-aware format, which
    /// is exactly the kind of thing that silently mis-reads a decimal comma.
    /// StoreKit hands over both forms, so both are carried.
    public let price: Decimal

    /// ISO 4217 code for `price` (`"USD"`, `"EUR"`). Revenue without a currency
    /// is uncomparable across storefronts, so the two always travel together.
    public let currencyCode: String

    public var id: SubscriptionPlan { plan }

    public init(
        plan: SubscriptionPlan,
        displayPrice: String,
        price: Decimal,
        currencyCode: String
    ) {
        self.plan = plan
        self.displayPrice = displayPrice
        self.price = price
        self.currencyCode = currencyCode
    }
}

extension SubscriptionProductInfo {

    /// Fixture prices for previews, snapshot tests, and the mock services. NOT a
    /// shipping path — the live `SubscriptionServiceImpl` returns StoreKit's
    /// real localized `displayPrice`. The USD strings here deliberately mirror
    /// the US storefront so deterministic test surfaces read naturally.
    public static let mocks: [SubscriptionProductInfo] = [
        .init(plan: .monthly,  displayPrice: "$4.99",  price: 4.99,  currencyCode: "USD"),
        .init(plan: .yearly,   displayPrice: "$29.99", price: 29.99, currencyCode: "USD"),
        .init(plan: .lifetime, displayPrice: "$79.99", price: 79.99, currencyCode: "USD"),
    ]

    /// `mocks` indexed by plan — the shape the paywall stores in state.
    public static var mocksByPlan: [SubscriptionPlan: SubscriptionProductInfo] {
        Dictionary(mocks.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
