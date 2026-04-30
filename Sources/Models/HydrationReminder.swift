//
//  HydrationReminder.swift
//  Pixfin
//
//  Created by Rokas on 30/04/2026.
//

import Foundation

public struct HydrationReminder: Identifiable, Hashable, Codable, Sendable {

    public let id: UUID
    public var hour: Int
    public var minute: Int
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        hour: Int,
        minute: Int,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.hour = hour
        self.minute = minute
        self.isEnabled = isEnabled
    }
}
