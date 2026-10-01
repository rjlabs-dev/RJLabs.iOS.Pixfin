//
//  SubscriptionPlan.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import Foundation

public enum SubscriptionPlan: String, Hashable, Codable, Sendable, CaseIterable {
    case monthly
    case yearly
    case lifetime
    /// The yearly plan at the special offer's price: a product of its own, in the same
    /// subscription group as the other two, so nobody can hold it beside them and its free
    /// trial is spent with theirs. It is sold in one place only, the offer a cancel at Apple's
    /// payment sheet opens over the paywall. The raw value is the analytics `plan`, so it is
    /// frozen once shipped.
    case yearlyDiscount = "yearly_discount"

    public var productID: String {
        switch self {
        case .monthly:        return "pixfin.subscription.monthly"
        case .yearly:         return "pixfin.subscription.yearly"
        case .lifetime:       return "pixfin.lifetime"
        case .yearlyDiscount: return "pixfin.subscription.yearly.discount"
        }
    }

    public var isRecurring: Bool {
        switch self {
        case .monthly, .yearly, .yearlyDiscount: return true
        case .lifetime:                          return false
        }
    }
}
