#if os(iOS)
import Foundation
import Models
import Testing
import UIKit

@testable import AppDependencies

/// Covers the sprite transport that carries a creature to the two products
/// which deliberately do not ship the art catalog - the watch app and the iOS
/// widget extension (Stack §5.3.1).
///
/// `.serialized` because `CreatureSpriteCache` is a **single slot** in a shared
/// App Group container: every `save` overwrites the one sprite and the one key,
/// so parallel tests would interleave writes. Each test also uses its own key,
/// which keeps a file left behind here from ever satisfying a lookup in another
/// bundle sharing that container.
@Suite(.serialized)
struct CreatureSpriteCacheTests {

    // MARK: - Key

    @Test("a key is the species and stage ids joined, matching the asset name")
    func keyMatchesAssetName() {
        // Deliberately the same string `Species.assetName(.stage(_:))` builds:
        // the key a phone stamps on a transfer is the asset name the art was
        // resolved from, so the two can be compared by eye when debugging.
        #expect(CreatureSpriteKey.make(speciesID: "goldfish", stageID: "fry") == "goldfish-fry")
        #expect(CreatureSpriteKey.make(speciesID: "gulper-eel", stageID: "sub-adult") == "gulper-eel-sub-adult")
    }

    // MARK: - Cache

    @Test("a saved sprite comes back for its own key")
    func savedSpriteRoundTrips() {
        let key = "cache-tests-round-trip"
        CreatureSpriteCache.save(pngData: Self.png(width: 40, height: 20), key: key)

        #expect(CreatureSpriteCache.cachedKey() == key)
        #expect(CreatureSpriteCache.image(for: key) != nil)
    }

    @Test("a sprite is withheld when the key asked for is not the one cached")
    func staleSpriteIsWithheld() {
        // The rule that makes a stale cache harmless rather than wrong. Between
        // a stage advance and its transfer landing, the snapshot names the new
        // stage while the cache still holds the old one - answering nil there
        // yields `symbolPlaceholder` for a moment instead of confidently
        // drawing the creature's *previous* stage, which would read as a bug.
        CreatureSpriteCache.save(pngData: Self.png(width: 40, height: 20), key: "cache-tests-stage-1")

        #expect(CreatureSpriteCache.image(for: "cache-tests-stage-2") == nil)
        #expect(CreatureSpriteCache.image(for: "cache-tests-stage-1") != nil)
    }

    @Test("undecodable bytes are reported as no sprite, not as a broken image")
    func undecodableSpriteIsNil() {
        // A truncated or interrupted transfer must fall back to the placeholder
        // rather than hand a caller a UIImage that draws nothing.
        CreatureSpriteCache.save(pngData: Data([0x00, 0x01, 0x02]), key: "cache-tests-garbage")

        #expect(CreatureSpriteCache.cachedKey() == "cache-tests-garbage")
        #expect(CreatureSpriteCache.image(for: "cache-tests-garbage") == nil)
    }

    // MARK: - Outbox

    @Test("the outbox records the last key sent and can be cleared")
    func outboxRecordsAndClears() {
        // The phone skips re-sending a sprite it has already transferred, so
        // this marker is what keeps a 0.3-2MB payload off the radio on every
        // distribution. `clear()` is what a failed transfer or a watch that
        // reports a missing sprite uses to force a re-send.
        CreatureSpriteOutbox.markSent(key: "outbox-tests-key")
        #expect(CreatureSpriteOutbox.sentKey() == "outbox-tests-key")

        CreatureSpriteOutbox.clear()
        #expect(CreatureSpriteOutbox.sentKey() == nil)
    }

    // MARK: - Transfer encoding

    @Test("encoding downscales past the cap and keeps the aspect ratio")
    func encodeDownscalesPreservingAspect() throws {
        let source = Self.image(width: 1400, height: 700)
        let data = try #require(CreatureSpriteTransfer.encode(source, maxDimension: 200))
        let encoded = try #require(UIImage(data: data))

        #expect(max(encoded.size.width, encoded.size.height) == 200)
        // 2:1 in, 2:1 out - a squashed creature is worse than a small one.
        #expect(encoded.size.width == 200)
        #expect(encoded.size.height == 100)
    }

    @Test("the two caps produce the sizes their consumers need")
    func capsMatchConsumers() throws {
        let source = Self.image(width: 1400, height: 700)

        // The watch draws in a 54pt frame; the widget's largest family is the
        // 752pt-wide iPad systemExtraLarge, hence the larger local cap.
        //
        // Unwrapped one step at a time rather than nested: `#require` is a macro
        // and cannot expand inside another `#require`.
        let watchData = try #require(
            CreatureSpriteTransfer.encode(source, maxDimension: CreatureSpriteTransfer.watchMaxDimension)
        )
        let widgetData = try #require(
            CreatureSpriteTransfer.encode(source, maxDimension: CreatureSpriteTransfer.widgetMaxDimension)
        )
        let watch = try #require(UIImage(data: watchData))
        let widget = try #require(UIImage(data: widgetData))

        #expect(watch.size.width == CreatureSpriteTransfer.watchMaxDimension)
        #expect(widget.size.width == CreatureSpriteTransfer.widgetMaxDimension)
        #expect(CreatureSpriteTransfer.watchMaxDimension < CreatureSpriteTransfer.widgetMaxDimension)
    }

    @Test("an image already under the cap is not resized")
    func encodeLeavesSmallImageAlone() throws {
        let source = Self.image(width: 120, height: 60)
        let data = try #require(CreatureSpriteTransfer.encode(source, maxDimension: 200))
        let encoded = try #require(UIImage(data: data))

        #expect(encoded.size.width == 120)
        #expect(encoded.size.height == 60)
    }

    @Test("encoding preserves transparency")
    func encodePreservesAlpha() throws {
        // Sprites are transparent PNGs drawn over the tank scene. An opaque
        // render context would put a black box behind the creature on the
        // wrist, which is why the encoder sets `format.opaque = false`.
        let data = try #require(CreatureSpriteTransfer.encode(Self.image(width: 800, height: 400), maxDimension: 200))
        let alpha = try #require(UIImage(data: data)?.cgImage?.alphaInfo)

        #expect(alpha != .none)
        #expect(alpha != .noneSkipFirst)
        #expect(alpha != .noneSkipLast)
    }

    // MARK: - Fixtures

    /// A transparent image with an opaque dot, so alpha survives a round trip
    /// and the result is not a uniformly blank bitmap.
    private static func image(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.red.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
        }
    }

    private static func png(width: CGFloat, height: CGFloat) -> Data {
        image(width: width, height: height).pngData() ?? Data()
    }
}
#endif
