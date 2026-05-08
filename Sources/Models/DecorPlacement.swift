import Foundation

/// One decor item placed inside a tank scene.
///
/// Decor items are static (no growth states) — they're cosmetic objects the
/// user drags into the tank from the decor catalog. Position is in normalized
/// scene coordinates (0…1, top-left origin) so the placement survives device
/// rotation and a future SpriteKit canvas resize without recomputing.
///
/// `decorItemID` is a forward-reference string — the `DecorItem` catalog model
/// ships with `DecorStoreFeature`. Defining the placement struct now avoids a
/// CloudKit schema-add later: archived gallery records ship with an empty
/// `[DecorPlacement]` array today and gain real entries once tanks start
/// archiving with decor placed.
///
/// `CGPoint` is intentionally avoided — Models stays platform-clean (no
/// `CoreGraphics` import) so the package can compile against any Apple
/// platform target.
public struct DecorPlacement: Hashable, Codable, Sendable, Identifiable {

    public let id: UUID
    public let decorItemID: String
    public let x: Double
    public let y: Double
    public let scale: Double
    public let flippedHorizontally: Bool

    public init(
        id: UUID = UUID(),
        decorItemID: String,
        x: Double,
        y: Double,
        scale: Double = 1.0,
        flippedHorizontally: Bool = false
    ) {
        self.id = id
        self.decorItemID = decorItemID
        self.x = x
        self.y = y
        self.scale = scale
        self.flippedHorizontally = flippedHorizontally
    }
}
