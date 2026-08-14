//
//  SubscriptionError.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import Foundation

public enum SubscriptionError: Error, Hashable, Sendable {
    case productNotFound
    case cancelled
    case pending
    case unknown
}

extension SubscriptionError: LocalizedError {

    /// A readable description so `error.localizedDescription` is meaningful in
    /// logs — instead of Foundation's default "operation couldn't be completed"
    /// boilerplate. Deliberately hardcoded English, not catalog-localized: these
    /// strings are never shown to the user (the paywall / Settings map to their
    /// own localized copy). **Not for analytics** — see `analyticsCode`.
    public var errorDescription: String? {
        switch self {
        case .productNotFound: return "This subscription isn't available right now."
        case .cancelled:       return "The purchase was cancelled."
        case .pending:         return "Your purchase is awaiting approval."
        case .unknown:         return "Something went wrong. Please try again."
        }
    }
}

extension SubscriptionError {

    /// Stable, groupable identifier for a failure — what analytics records
    /// instead of a message.
    ///
    /// A `localizedDescription` cannot do this job. StoreKit and Foundation
    /// errors localize theirs, so one failure arrives under as many different
    /// strings as the app has languages and nothing aggregates; the set is also
    /// unbounded, since any error at all can reach these paths. A closed enum of
    /// codes groups, and `unknown` keeps the cardinality finite no matter what
    /// turns up.
    public var analyticsCode: String {
        switch self {
        case .productNotFound: return "product_not_found"
        case .cancelled:       return "cancelled"
        case .pending:         return "pending"
        case .unknown:         return "unknown"
        }
    }

    /// Classifies any error reaching a purchase / restore path. Anything that
    /// isn't one of ours is `unknown` — deliberately one bucket rather than the
    /// error's own text, because the alternative is exactly the unbounded
    /// cardinality this exists to prevent.
    public static func analyticsCode(for error: any Error) -> String {
        (error as? SubscriptionError)?.analyticsCode ?? SubscriptionError.unknown.analyticsCode
    }
}
