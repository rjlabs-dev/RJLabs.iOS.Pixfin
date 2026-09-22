import Foundation
import Models
import Synchronization
import UIKit

// MARK: - Identity

/// The identity of one growth-stage sprite: `"<species.id>-<stage.id>"`, or
/// `"<species.id>-<variant.id>-<stage.id>"` when a colour morph is applied.
///
/// Deliberately the same string `Species.assetName(.stage(_:variant:))` builds,
/// so the key a phone stamps on a transfer is the asset name the art was
/// resolved from. Every component is frozen once it ships, so a key is stable
/// across releases and safe to compare against a cached one.
///
/// **The variant has to be in the key, and it is not a cosmetic detail.** Both
/// push paths dedupe on this string - the widget write guards on
/// `CreatureSpriteCache.cachedKey() != key` and the watch transfer on
/// `CreatureSpriteOutbox.beginSend(key:)` - so a key that ignored the morph
/// would produce no write at all for a user whose previous tank was the same
/// species at the same stage. The home screen and the wrist would keep drawing
/// the un-morphed creature indefinitely, on the two surfaces the creature is
/// most often seen on.
public enum CreatureSpriteKey {

    public static func make(speciesID: String, stageID: String, variantID: String? = nil) -> String {
        // The nil branch must keep producing exactly "<species>-<stage>": those
        // are the App Group cache keys already on shipped devices, and a
        // canonical creature must not be invalidated by this gaining a
        // component.
        variantID.map { "\(speciesID)-\($0)-\(stageID)" } ?? "\(speciesID)-\(stageID)"
    }

    public static func make(species: Species, stage: GrowthStage, variantID: String? = nil) -> String {
        make(speciesID: species.id, stageID: stage.id, variantID: variantID)
    }
}

// MARK: - Inbound cache (watch)

/// The cache of the one creature sprite a product renders when it does not
/// ship the art catalog - the watch app and complication on the wrist, the
/// home-screen widget extension on the phone.
///
/// Three products deliberately do not link `CreatureArt`, because Xcode copies
/// an SPM resource bundle into every product that links its target: the watch
/// app and its complication (93 MB against a 75 MB ceiling - impossible at any
/// level of deduplication), and the iOS widget extension (a second full copy of
/// the catalog inside the app). Each renders exactly one sprite, so each reads
/// it from here instead.
///
/// Two writers, one shape. On the **phone** the app writes the sprite for its
/// own widget, a local App Group write. On the **watch** it arrives over
/// `WatchConnectivity` and the receiving side writes it. The containers are
/// per-device, so the two never collide - it is the same App Group arrangement
/// `WatchSnapshotStore` already uses so a widget or complication renders
/// without its host app running.
///
/// The sprite is stored beside the key it was sent under, and `image(for:)`
/// only returns it when the two agree. That is what makes a stale cache
/// harmless rather than wrong: right after a stage advance the snapshot names
/// the new stage while the transfer for it is still in flight, and answering
/// `nil` there yields the species' `symbolPlaceholder` for a moment instead of
/// confidently drawing the creature's previous stage.
///
/// One slot, not a history. A tank only ever moves forward through its stages,
/// so a previous sprite can never be asked for again.
public enum CreatureSpriteCache {

    static var spriteURL: URL { AppGroup.containerURL.appending(path: "creature-sprite.png") }
    static var keyURL: URL { AppGroup.containerURL.appending(path: "creature-sprite.key") }

    /// The key the cached sprite was stored under, or `nil` when nothing has
    /// been received yet.
    public static func cachedKey() -> String? {
        guard let data = try? Data(contentsOf: keyURL) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Decoded sprite held in memory, so a SwiftUI body that asks for it on
    /// every render does not go to disk on every render.
    ///
    /// This matters more than a normal cache would: `AppGroup.containerURL` is
    /// a *computed* property, so each `spriteURL` / `keyURL` access runs a fresh
    /// `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`
    /// syscall. Reading straight through would put two container lookups, a
    /// file read and a PNG decode inside `TankGlancePage.body`.
    private static let memo = Mutex<(key: String, image: UIImage)?>(nil)

    /// The cached sprite, but only if it is the one `key` asks for.
    ///
    /// Returning `nil` on a key mismatch is what keeps a stale cache harmless:
    /// between a stage advance and its transfer landing, the caller draws
    /// `symbolPlaceholder` rather than the creature's previous stage.
    public static func image(for key: String) -> UIImage? {
        if let hit = memo.withLock({ $0 }), hit.key == key { return hit.image }
        guard cachedKey() == key, let data = try? Data(contentsOf: spriteURL) else { return nil }
        guard let image = UIImage(data: data) else { return nil }
        memo.withLock { $0 = (key: key, image: image) }
        return image
    }

    /// Convenience for the render sites, which hold a species and a stage
    /// rather than a key.
    public static func image(species: Species, stage: GrowthStage, variantID: String? = nil) -> UIImage? {
        image(for: CreatureSpriteKey.make(species: species, stage: stage, variantID: variantID))
    }

    /// Store a received sprite. The PNG lands first and the key second, so a
    /// write interrupted midway leaves the key pointing at the *previous*
    /// sprite rather than claiming the new one is present - which `image(for:)`
    /// then rejects, falling back to the placeholder.
    public static func save(pngData: Data, key: String) {
        guard (try? pngData.write(to: spriteURL, options: [.atomic])) != nil else { return }
        try? Data(key.utf8).write(to: keyURL, options: [.atomic])
        // Drop the memo rather than filling it: this runs on the WCSession
        // delegate queue, and decoding here would put the work on that queue
        // for an image the wrist may not draw for a while. The next read
        // repopulates it.
        memo.withLock { $0 = nil }
    }
}

// MARK: - Outbound marker (phone)

/// The phone's record of which sprite it has already sent to the watch.
///
/// A snapshot is pushed on every change to any synced `@Shared` slice, which is
/// often - every step delivery, every rename. A sprite is 0.3 MB to 2 MB, so
/// attaching one to each push would be an absurd amount of radio for a picture
/// that only changes on a stage advance. This records the last key actually
/// transferred so `WatchSyncFeature` can send one only when the creature's
/// appearance really changed.
///
/// It lives in the App Group rather than in reducer state so the answer
/// survives relaunch; otherwise every cold start would re-send a sprite the
/// watch already has.
public enum CreatureSpriteOutbox {

    static var keyURL: URL { AppGroup.containerURL.appending(path: "creature-sprite-sent.key") }

    /// Keys currently being encoded or handed to the transport.
    ///
    /// The persisted marker cannot serialise a send on its own, because reading it and
    /// writing it sit either side of a suspension point: the sender reads the marker,
    /// awaits the encode and the queueing, and only then records the key.
    /// `WatchSyncFeature.distribute` returns one effect per shared-state change and
    /// several run at once around launch - the launch push, the reachability re-push, a
    /// CloudKit restore and the launch reconcile all land within a moment of each
    /// other - so every one of them read `nil` and every one queued the same sprite. A
    /// device log showed one creature's first stage transferred three times, its next
    /// once, and the one after twice, tracking how many distributions happened to
    /// overlap rather than anything about the creature.
    ///
    /// In-process is the whole scope of the problem. The phone is the only writer; the
    /// watch and the widget only read the cache this marker guards.
    private static let inFlight = Mutex<Set<String>>([])

    /// The last key handed to `WatchSyncService.pushSprite`, or `nil` if none.
    public static func sentKey() -> String? {
        guard let data = try? Data(contentsOf: keyURL) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Atomically reserve `key` for sending, returning `false` when it has already been
    /// sent or another distribution is sending it right now.
    ///
    /// Pair every `true` with `endSend`, and do it from a `defer` rather than the success
    /// path: an effect cancelled mid-send unwinds through the defer, where a claim left
    /// behind would block that key until the creature's next stage - days away on a
    /// steady-state tank.
    public static func beginSend(key: String) -> Bool {
        inFlight.withLock { keys in
            guard sentKey() != key else { return false }
            return keys.insert(key).inserted
        }
    }

    /// Release a claim, recording the key as sent only if it reached the transport.
    ///
    /// A send that never got that far leaves the marker untouched, so the next
    /// distribution retries - the same behaviour the pre-claim code had, which recorded
    /// the key only once `pushSprite` accepted it.
    public static func endSend(key: String, sent: Bool) {
        inFlight.withLock { keys in
            keys.remove(key)
            guard sent else { return }
            markSent(key: key)
        }
    }

    /// Records `key` as sent outright, without going through a claim.
    ///
    /// The direct setter, kept for seeding a known state; the send path uses
    /// `beginSend`/`endSend` so that concurrent distributions cannot both claim one key.
    public static func markSent(key: String) {
        try? Data(key.utf8).write(to: keyURL, options: [.atomic])
    }

    /// Clears the marker so the next push re-sends. Used when a transfer fails
    /// and when the watch reports it has no cached sprite.
    public static func clear() {
        try? FileManager.default.removeItem(at: keyURL)
    }
}

// MARK: - Transfer encoding (phone)

#if os(iOS)
/// Prepares a growth-stage sprite for the WatchConnectivity link.
///
/// **`#if os(iOS)` and not `#if canImport(UIKit)`**: `UIGraphicsImageRenderer`
/// does not exist on watchOS even though UIKit imports there, the same trap
/// `ParticleEmitterFactory` records. Only the phone ever encodes a sprite, so
/// compiling this out of the watch costs nothing.
public enum CreatureSpriteTransfer {

    /// Long-edge cap, in pixels, for a sprite crossing the watch link.
    ///
    /// `TankGlancePage` constrains the creature's **height** to 54 pt and leaves
    /// its width free, so a wide sprite becomes width-bound and is drawn across
    /// the full ~205 pt glance instead. 29 of the 153 stage sprites exceed the
    /// 3.61:1 aspect where that happens, and an Apple Watch Ultra is scale 2, so
    /// the real requirement is ~410 px rather than the ~110 px a height-bound
    /// creature needs. 400 covers every shipped sprite with the width-bound case
    /// included.
    ///
    /// Still two orders of magnitude under the source art (1024–2132 px, 0.3–2 MB
    /// per file), which is the point. `transferFile` is opportunistic and gets
    /// deprioritised when the watch is on battery or out of range, so a
    /// megabyte-scale payload can leave the wrist on `symbolPlaceholder` for
    /// minutes; at this size it lands almost immediately.
    public static let watchMaxDimension: CGFloat = 400

    /// Long-edge cap for the copy the phone caches for its own home-screen
    /// widget, which does not ship the art catalog either.
    ///
    /// **The binding family is `systemLarge` on the largest iPhone, not the
    /// iPad's `systemExtraLarge`** - a trap this constant fell into at 600 px.
    /// Reasoning from the iPad's 752 pt canvas compares the wrong numbers:
    /// iPad is scale **2** and iPhone is scale **3**, so `systemExtraLarge`
    /// needs ~692 px while `systemLarge` - the family most people actually
    /// place - needs ~966 px, because its sprite takes the widget's full width
    /// (`.frame(maxWidth: .infinity, maxHeight: .infinity)`). At 600 px that
    /// was a 1.6x upscale on the app's most-placed glance surface.
    ///
    /// 1100 covers every family and matches the catalog's own working ceiling,
    /// so for most sprites the cache write is close to a straight copy. Unlike
    /// the watch's cap this never crosses a radio link - it is a local App Group
    /// write - so the only cost is disk.
    public static let widgetMaxDimension: CGFloat = 1100

    /// PNG bytes for `image`, downscaled when it exceeds `maxDimension`.
    ///
    /// **This resizes a derived copy only.** Nothing in the shipped catalog
    /// changes and every surface that *does* link `CreatureArt` still draws the
    /// full-resolution asset - this is an encoding for the two products that
    /// deliberately do not ship it.
    public static func encode(_ image: UIImage, maxDimension: CGFloat) -> Data? {
        let longEdge = max(image.size.width, image.size.height)
        guard longEdge > maxDimension, longEdge > 0 else { return image.pngData() }

        let ratio = maxDimension / longEdge
        let target = CGSize(
            width: max(1, (image.size.width * ratio).rounded()),
            height: max(1, (image.size.height * ratio).rounded())
        )
        let format = UIGraphicsImageRendererFormat.default()
        // These sprites are universal single-scale assets, so `image.size` is
        // already in pixels; scale 1 keeps `target` meaning pixels too rather
        // than being multiplied again by the device's screen scale.
        format.scale = 1
        // Sprites are transparent PNGs and must stay that way - an opaque
        // context would put a black box behind the creature on the wrist.
        format.opaque = false

        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.pngData()
    }
}
#endif
