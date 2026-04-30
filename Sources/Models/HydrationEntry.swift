//
//  HydrationEntry.swift
//  Pixfin
//
//  Created by Rokas on 29/04/2026.
//

import Foundation

public struct HydrationEntry: Identifiable, Hashable, Codable, Sendable {

    public let id: UUID
    public let loggedAt: Date

    public init(id: UUID = UUID(), loggedAt: Date) {
        self.id = id
        self.loggedAt = loggedAt
    }
}
