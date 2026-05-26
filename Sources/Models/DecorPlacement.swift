import Foundation

/// One decor item placed inside a tank scene.
///
/// Decor items are static (no growth states) — they're cosmetic objects the
/// user drags into the tank from the decor catalog. Position is in normalized
/// scene coordinates (0…1, top-left origin) so the placement survives device
/// rotation and a future SpriteKit canvas resize without recomputing.
///
/// `decorItemID` is a forward-reference string — the `DecorItem` catalog model
/// will ship with a future decor feature. Defining the placement struct now
/// avoids a CloudKit schema-add later: archived gallery records ship with an
/// empty `[DecorPlacement]` array today and would gain real entries only if
/// decor returns in a later release.
///
/// `CGPoint` is intentionally avoided — Models stays platform-clean (no
/// `CoreGraphics` import) so the package can compile against any Apple
/// platform target.
public struct DecorPlacement: Hashable, Codable, Sendable, Identifiable {

    public let id: UUID
    public let decorItemID: String
    public let x: Double
    public let y: Double

    public init(
        id: UUID = UUID(),
        decorItemID: String,
        x: Double,
        y: Double
    ) {
        self.id = id
        self.decorItemID = decorItemID
        self.x = x
        self.y = y
    }
}
