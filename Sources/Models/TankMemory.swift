import Foundation

/// A moment the reader kept from a running tank: a photo they took, a line they wrote, or both,
/// filed under the creature's growth stage at the time.
///
/// **One per stage per tank.** A tank holds at most one memory for each stage; a second one for
/// the same stage replaces the first, and only after the reader says so. Memories can be
/// added or replaced only while their tank is running, and are frozen once it is archived.
/// Nothing ever deletes one: there is no delete control anywhere.
///
/// Metadata only, about a hundred bytes: the photo itself is two files on the device, the
/// full-size picture and its thumbnail, named by `photoID` (`MemoryPhotoRepository`), so this
/// value never carries pixels.
public struct TankMemory: Codable, Equatable, Identifiable, Sendable {

    /// The longest a caption may be, in Characters (grapheme clusters), so an emoji or an
    /// accented letter costs the reader one, which is what they see on screen. One line on a
    /// phone at body size, give or take; the field scrolls past that.
    public static let captionMaxLength = 60

    public let id: UUID
    public let tankID: Tank.ID
    /// The creature's growth stage when the memory was made, as an index into its species'
    /// ladder.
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

extension Array where Element == TankMemory {

    /// The memory kept for `stageIndex` of the tank `tankID`, if there is one.
    public func memory(tankID: Tank.ID, stageIndex: Int) -> TankMemory? {
        first { $0.tankID == tankID && $0.stageIndex == stageIndex }
    }

    /// Files `memory`, replacing the one already kept for its tank and stage in place, so the
    /// collection keeps one per stage whatever order things happen in. Returns whether one was
    /// replaced.
    @discardableResult
    public mutating func upsert(_ memory: TankMemory) -> Bool {
        if let index = firstIndex(where: { $0.tankID == memory.tankID && $0.stageIndex == memory.stageIndex }) {
            self[index] = memory
            return true
        }
        append(memory)
        return false
    }
}
