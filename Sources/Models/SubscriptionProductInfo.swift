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

    /// StoreKit's own `Product.priceFormatStyle` — the style it used to produce
    /// `displayPrice`, carrying the **storefront's** locale rather than the
    /// device's.
    ///
    /// It exists because the paywall composes one figure StoreKit never supplies:
    /// the yearly price over twelve months, the big figure on the yearly card.
    /// Formatting that from `code` alone falls back to
    /// `Locale.autoupdatingCurrent`, which formats the *storefront's* currency
    /// with the *device's* conventions - so a US-storefront price on a European
    /// device rendered as `US$59,88` beside StoreKit's own `$29.99`: the ISO
    /// disambiguation prefix appears because the device locale is not the
    /// currency's home, and the decimal comma is the device's separator. Two
    /// prices in one row disagreeing on both is worse than either alone.
    ///
    /// Defaults to a style built from `currencyCode` in the device locale, which
    /// is exactly that wrong-but-harmless behaviour - correct for the USD
    /// fixtures, and what every non-StoreKit construction site wants. The live
    /// service passes the real thing.
    public let priceFormatStyle: Decimal.FormatStyle.Currency

    /// Whether this plan carries a free trial the *current* Apple ID can start:
    /// the product is configured with a free-trial introductory offer AND
    /// StoreKit reports the account still eligible for it. Both halves matter.
    /// An introductory offer is consumed once per subscription group, so a
    /// lapsed subscriber gets the same product back with the same offer
    /// attached and is not eligible - which is exactly the case the paywall's
    /// copy has to stop promising a trial for. Defaults to `false` so a caller
    /// that forgets it under-promises rather than over-promises.
    public let isTrialAvailable: Bool

    public var id: SubscriptionPlan { plan }

    public init(
        plan: SubscriptionPlan,
        displayPrice: String,
        price: Decimal,
        currencyCode: String,
        isTrialAvailable: Bool = false,
        priceFormatStyle: Decimal.FormatStyle.Currency? = nil
    ) {
        self.plan = plan
        self.displayPrice = displayPrice
        self.price = price
        self.currencyCode = currencyCode
        self.isTrialAvailable = isTrialAvailable
        // Resolved in the body rather than as a parameter default, which cannot
        // reference another parameter.
        self.priceFormatStyle = priceFormatStyle ?? Decimal.FormatStyle.Currency(code: currencyCode)
    }

    /// A copy with the trial flag replaced, for tests and previews that need
    /// the "already used the trial" shape without re-typing a price fixture.
    public func withTrialAvailable(_ isTrialAvailable: Bool) -> SubscriptionProductInfo {
        SubscriptionProductInfo(
            plan: plan,
            displayPrice: displayPrice,
            price: price,
            currencyCode: currencyCode,
            isTrialAvailable: isTrialAvailable,
            priceFormatStyle: priceFormatStyle
        )
    }
}

extension SubscriptionProductInfo {

    /// Fixture prices for previews, snapshot tests, and the mock services. NOT a
    /// shipping path — the live `SubscriptionServiceImpl` returns StoreKit's
    /// real localized `displayPrice`. The USD strings here deliberately mirror
    /// the US storefront so deterministic test surfaces read naturally.
    ///
    /// `priceFormatStyle` is left to default here, so the composed yearly
    /// price a month follows whatever locale the test machine is in. That is the
    /// same latitude the numbers already have (a snapshot's grouping separator
    /// comes from the recording machine's Region), so it is consistent rather
    /// than newly loose.
    ///
    /// **No Lifetime row**, because Lifetime is no longer sold: the live fetch
    /// still asks for it, so a storefront that has it on sale returns it, but no
    /// surface draws it.
    ///
    /// **The special offer's discounted yearly plan is here**, although the prices
    /// page never draws it: the offer a cancel at Apple's sheet opens only goes up
    /// once StoreKit has priced it, so a fixture without it would leave every mock
    /// and preview unable to show the offer at all.
    public static let mocks: [SubscriptionProductInfo] = [
        .init(plan: .monthly, displayPrice: "$9.99",  price: 9.99,  currencyCode: "USD"),
        // The two yearly products carry an introductory offer - the plan's free
        // week, and the special offer's three days - and the fixture models a
        // first-time buyer who is eligible for it.
        .init(plan: .yearly,  displayPrice: "$44.99", price: 44.99, currencyCode: "USD", isTrialAvailable: true),
        .init(plan: .yearlyDiscount, displayPrice: "$22.99", price: 22.99, currencyCode: "USD", isTrialAvailable: true),
    ]

    /// `mocks` indexed by plan — the shape the paywall stores in state.
    public static var mocksByPlan: [SubscriptionPlan: SubscriptionProductInfo] {
        Dictionary(mocks.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
