import Foundation

/// The water a glance draws behind the tank: the home-screen widget's system
/// families, and the watch app.
///
/// A value rather than a view, so the two halves can live where they belong: the
/// rule that picks it for a snapshot (`WatchTankSnapshot.glanceWater`) needs the
/// step arithmetic and the journey catalog, and the view that draws it
/// (`GlanceWaterBackdrop`) needs neither. Never encoded into a store, like the
/// `JourneyScene` it carries.
public enum GlanceWater: Hashable, Sendable {

    /// A tank's journey, at the keyframe the tank is drawing. The theme gives the
    /// stops for a keyframe that names none, which no shipped journey does.
    case journey(JourneyScene, theme: SpeciesTheme)

    /// No tank: Still Water, the app's "nothing chosen yet" water, which the
    /// onboarding tour and the new-tank flow draw before a biome is picked.
    case stillWater
}
