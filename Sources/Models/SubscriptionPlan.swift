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

    public var productID: String {
        switch self {
        case .monthly:  return "pixfin.subscription.monthly"
        case .yearly:   return "pixfin.subscription.yearly"
        case .lifetime: return "pixfin.lifetime"
        }
    }

    public var isRecurring: Bool {
        switch self {
        case .monthly, .yearly: return true
        case .lifetime:         return false
        }
    }
}
