//
//  WalkReminder.swift
//  Pixfin
//
//  Created by Rokas on 30/04/2026.
//

import Foundation

/// One time of day the user has asked to be nudged to go for their walk.
///
/// Persisted as a plain array by `WalkRemindersFeature`; the stored JSON is
/// this type's property names, so the type may be renamed but its properties
/// may not. It has been once already: these were water reminders until water
/// stopped counting toward anything, and a schedule saved as water reminders
/// decodes as walk reminders unchanged - same file, same four properties.
public struct WalkReminder: Identifiable, Hashable, Codable, Sendable {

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
