import Foundation

/// A moment the reader kept from a running tank: a photo they took, a line they wrote, or both,
/// from one day of the tank, with the creature's growth stage at the time.
///
/// **One per day per tank.** A tank holds at most one memory for each calendar day it runs; a
/// second one on the same day replaces the first, and only after the reader says so. The day is
/// the calendar day of `createdAt` (as the tank counts its own days, `TankDayCounter`), so it is
/// worked out rather than stored. It used to be one per growth stage, and the day replaced it
/// (2026-11-24): a stage is the app's bookkeeping, a day is the reader's own, walking happens
/// daily, and stages pass at uneven speeds, so one per stage kept three memories of one tank and
/// seven of another for the same walking. `stageIndex` stays: the stage the creature was at,
/// which analytics report and a later stage-based telling can read. Memories can be
/// added or replaced only while their tank is running, and are frozen once it is archived.
/// Nothing ever deletes one: there is no delete control anywhere.
///
/// Metadata only, about a hundred bytes: the photo itself is two files on the device, the
/// full-size picture and its thumbnail, named by `photoID` (`MemoryPhotoRepository`), so this
/// value never carries pixels.
public struct TankMemory: Codable, Hashable, Identifiable, Sendable {

    /// The longest a caption may be, in Characters (grapheme clusters), so an emoji or an
    /// accented letter costs the reader one, which is what they see on screen. One line on a
    /// phone at body size, give or take; the field scrolls past that.
    public static let captionMaxLength = 60

    public let id: UUID
    public let tankID: Tank.ID
    /// The creature's growth stage when the memory was made, as an index into its species'
    /// ladder. Recorded, not a key: memories are kept one per day.
    public let stageIndex: Int
    public let createdAt: Date
    /// The reader's line, or `nil` for none. Never empty: an empty or blank line is stored as
    /// `nil` (`normalizedCaption`).
    public var caption: String?
    /// The photo's file name stem, or `nil` for a memory with no photo (no camera, or camera
    /// access refused).
    public var photoID: UUID?

    public init(
        id: UUID,
        tankID: Tank.ID,
        stageIndex: Int,
        createdAt: Date,
        caption: String? = nil,
        photoID: UUID? = nil
    ) {
        self.id = id
        self.tankID = tankID
        self.stageIndex = stageIndex
        self.createdAt = createdAt
        self.caption = caption
        self.photoID = photoID
    }

    /// `raw` reduced to what the caption field may hold: newlines removed, then clamped to
    /// `captionMaxLength` Characters. The creature name's rule (`Tank.sanitizedCompanionName`)
    /// with its own length: the field is a single line, and a pasted newline would otherwise
    /// cut the caption wherever it is drawn on one line.
    public static func sanitizedCaption(_ raw: String) -> String {
        let withoutNewlines = raw.split(whereSeparator: \.isNewline).joined()
        return String(withoutNewlines.prefix(captionMaxLength))
    }

    /// The caption as stored: sanitized, trimmed, and `nil` when nothing is left.
    public static func normalizedCaption(_ raw: String) -> String? {
        let trimmed = sanitizedCaption(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension TankMemory {

    /// The order a tank's memories are shown in: the order they were kept, the earlier stage
    /// first on a tie (two memories with one timestamp, as only fixtures have), then by id, so
    /// the order never depends on the sort.
    public static func chronological(_ lhs: TankMemory, _ rhs: TankMemory) -> Bool {
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        if lhs.stageIndex != rhs.stageIndex { return lhs.stageIndex < rhs.stageIndex }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

extension Array where Element == TankMemory {

    /// The memory the tank `tankID` kept on the calendar day of `date`, if there is one.
    public func memory(
        tankID: Tank.ID,
        keptOnSameDayAs date: Date,
        calendar: Calendar = .current
    ) -> TankMemory? {
        first { $0.tankID == tankID && calendar.isDate($0.createdAt, inSameDayAs: date) }
    }

    /// The tank `tankID`'s memories, in the order they were kept.
    public func memories(ofTank tankID: Tank.ID) -> [TankMemory] {
        filter { $0.tankID == tankID }.sorted(by: TankMemory.chronological)
    }

    /// Files `memory`, replacing the one its tank already kept that day in place, so the
    /// collection keeps one per day whatever order things happen in. Returns whether one was
    /// replaced.
    @discardableResult
    public mutating func upsert(_ memory: TankMemory, calendar: Calendar = .current) -> Bool {
        if let index = firstIndex(where: {
            $0.tankID == memory.tankID && calendar.isDate($0.createdAt, inSameDayAs: memory.createdAt)
        }) {
            self[index] = memory
            return true
        }
        append(memory)
        return false
    }

    /// These memories with another device's (`cloud`, from iCloud) merged in, still one per
    /// tank per day. A memory already here is kept as it is; a new one is added, or takes the
    /// place of this device's memory for that day when it was kept later (the other device
    /// replaced it). `displacedPhotoIDs` are the photos of the memories it replaced here,
    /// which nothing points at any more. Unchanged, in its own order, when nothing came in.
    public func merging(
        cloud: [TankMemory],
        calendar: Calendar = .current
    ) -> (memories: [TankMemory], displacedPhotoIDs: [UUID]) {
        var merged = self
        var displaced: [UUID] = []
        var changed = false
        let known = Set(map(\.id))
        for memory in cloud.sorted(by: TankMemory.chronological) where !known.contains(memory.id) {
            if let index = merged.firstIndex(where: {
                $0.tankID == memory.tankID && calendar.isDate($0.createdAt, inSameDayAs: memory.createdAt)
            }) {
                // The later of the two is the day's memory; an earlier one from the cloud is
                // one this device has replaced already.
                guard memory.createdAt > merged[index].createdAt else { continue }
                if let photoID = merged[index].photoID { displaced.append(photoID) }
                merged[index] = memory
            } else {
                merged.append(memory)
            }
            changed = true
        }
        guard changed else { return (self, []) }
        return (merged.sorted(by: TankMemory.chronological), displaced)
    }
}
