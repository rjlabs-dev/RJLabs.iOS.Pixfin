//
//  SubscriptionEnding.swift
//  Pixfin
//
//  Created by Rokas on 08/10/2026.
//

import Foundation

/// A subscription that is still running and will not renew: the reader cancelled it, in Apple's
/// subscription settings or anywhere else, and it lapses at `endsAt`. A free trial, a paid month
/// or year, the special offer's discounted year and an offer code's free period all end up here
/// the same way once their auto-renewal is switched off.
///
/// What the tank's resubscribe banner draws, from `@Shared(.subscriptionEnding)`, which only the
/// subscription service writes. `nil` there means nothing is ending: a subscription that renews,
/// a Lifetime purchase, or no subscription at all.
public struct SubscriptionEnding: Hashable, Codable, Sendable {

    /// When the subscription stops: the end of the period already paid for, or of the free trial.
    public let endsAt: Date

    /// Whether the period running out is a free one - a free trial, or an offer code's free
    /// period. The banner says "Your trial ends" for it rather than "Your subscription ends".
    public let isFreeTrial: Bool

    /// The plan that is ending, for analytics. `nil` for a product this version does not know.
    public let plan: SubscriptionPlan?

    public init(endsAt: Date, isFreeTrial: Bool, plan: SubscriptionPlan?) {
        self.endsAt = endsAt
        self.isFreeTrial = isFreeTrial
        self.plan = plan
    }
}
