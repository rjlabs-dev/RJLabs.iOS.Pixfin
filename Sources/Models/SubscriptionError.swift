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
    /// analytics (`*_restore_failed.error_message`) and logs — instead of
    /// Foundation's default "operation couldn't be completed" boilerplate.
    /// Deliberately hardcoded English, not catalog-localized: these strings are
    /// never shown to the user (the paywall / Settings map to their own
    /// localized copy), so a stable string is better for analytics aggregation.
    public var errorDescription: String? {
        switch self {
        case .productNotFound: return "This subscription isn't available right now."
        case .cancelled:       return "The purchase was cancelled."
        case .pending:         return "Your purchase is awaiting approval."
        case .unknown:         return "Something went wrong. Please try again."
        }
    }
}
