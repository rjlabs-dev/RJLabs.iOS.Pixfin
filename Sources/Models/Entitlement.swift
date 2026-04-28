//
//  Entitlement.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import Foundation

public struct Entitlement: Hashable, Codable, Sendable {

    public enum Status: Hashable, Codable, Sendable {
        case notSubscribed
        case trialActive(until: Date)
        case subscribed(renewsOn: Date?)
        case lifetime
    }

    public let status: Status

    public init(status: Status) {
        self.status = status
    }

    public static let notSubscribed = Entitlement(status: .notSubscribed)
    public static let lifetime      = Entitlement(status: .lifetime)

    public var isPremium: Bool {
        switch status {
        case .notSubscribed:
            return false
        case .trialActive, .subscribed, .lifetime:
            return true
        }
    }
}
