import Foundation

/// A journey's scene resolved at one point in its progress — everything needed
/// to draw that water without reaching the bundled catalog.
///
/// Journeys are stored by id and re-resolved at render time, which is right for
/// every surface that can reach `JourneyRepository`. The share cards cannot:
/// they live in `SharedUI`, the repository lives in `AppDependencies`, and
/// neither depends on the other. So the feature firing the share resolves the
/// scene and packs it — the same shape as the budgets and segment counts the
/// share payload already carries pre-resolved, and for the same reason: the card
/// draws, it never derives.
///
/// Deliberately a *snapshot* of the keyframe by value rather than a journey id.
/// A card is rendered the instant it is shared and never persisted, so there is
/// nothing here to migrate and no permanent-registry rule to honour — this type
/// is never encoded into a store. `journeyID` rides along only to seed the
/// particle scatter, so two journeys never land their water in the same places.
public struct JourneyScene: Hashable, Sendable {

    /// The journey this was resolved from. Identity, not a lookup key — nothing
    /// re-resolves from it.
    public let journeyID: String

    /// The keyframe at `progress`: gradient stops, hue shift, particle layer and
    /// light rays. The exact value the live tank's backdrop reads.
    public let keyframe: Keyframe

    /// Steps fraction, 0…1. Picks the keyframe and drives the particle density
    /// ramp, so a nearly-finished tank renders as busy as its own screen.
    public let progress: Double

    public init(journeyID: String, keyframe: Keyframe, progress: Double) {
        self.journeyID = journeyID
        self.keyframe = keyframe
        self.progress = progress
    }

    /// The ordinary path: a journey at a tank's steps progress. Clamps, because
    /// a step delta can overshoot its budget and a keyframe lookup past 1 would
    /// be the caller's bug rather than the catalog's.
    public init(journey: Journey, progress: Double) {
        let clamped = max(0, min(1, progress))
        self.init(
            journeyID: journey.id,
            keyframe: journey.keyframe(atProgress: clamped),
            progress: clamped
        )
    }
}
