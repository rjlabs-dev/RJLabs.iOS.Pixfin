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
