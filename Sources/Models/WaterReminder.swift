//
//  WaterReminder.swift
//  Pixfin
//
//  Created by Rokas on 30/04/2026.
//

import Foundation

/// One time of day the user has asked to be nudged to drink.
///
/// Persisted as a plain array by `WaterRemindersFeature`; the stored JSON is
/// this type's property names, so the type may be renamed but its properties
/// may not.
public struct WaterReminder: Identifiable, Hashable, Codable, Sendable {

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
