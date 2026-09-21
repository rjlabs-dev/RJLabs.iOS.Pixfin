import CoreGraphics
import Models

/// The electric eel's crackle: which creature carries one, and how far around it
/// the sparks reach. The emitter itself is `ParticleEmitterFactory.makeElectricSpark`.
///
/// **It lives here rather than on `TankScene`, where it started, because the paywall
/// draws the eel too.** The tank and onboarding's showcase reach it through
/// `TankScene`, which forwards here; the paywall's opening carousel is a leaf that
/// depends on no feature target, so it cannot link `CreatureSimulation` and asks
/// this directly. One rule and one field, so the eels on all three surfaces cannot
/// drift apart.
public enum ElectricAura {

    /// Species id of the electric eel, matched against the bundled catalog.
    /// Frozen once a species ships - it is the sprite-asset prefix and an
    /// analytics value as well - so matching on it here is safe.
    private static let electricEelSpeciesID = "electric-eel"

    /// Whether this creature is wrapped in a permanent electric crackle.
    ///
    /// Keyed off the species and nothing else, which is the whole point: the
    /// eel discharges wherever it is raised, so the aura is deliberately blind
    /// to the journey, the growth stage and the progress bars. Nothing about a
    /// tank turns it on or off.
    ///
    /// It is a species *trait* rendered here rather than a field on `Species`
    /// for the same reason `MotionArchetype` is derived rather than stored - an
    /// emitter is rendering, and `Models` sits at the bottom of the DAG holding
    /// domain data.
    public static func emits(species: Species) -> Bool {
        species.id == electricEelSpeciesID
    }

    /// How far past the creature's rendered sprite the spark field reaches, as a
    /// fraction of the sprite's **width** - added to all four sides, so the
    /// discharge surrounds the animal by the same distance whichever way you
    /// look from it. That is what a field around a body is; the box it produces
    /// comes out wider than tall only because the animal is.
    ///
    /// **One reach, keyed to one axis, is the whole point.** This was a pair of
    /// per-axis multipliers first, and a fraction of each axis necessarily buys
    /// less room on the shorter one - so the same factor that cleared the eel's
    /// flanks generously left the field clipped close above and below it. Keying
    /// both to the width removes that asymmetry by construction rather than by
    /// keeping two numbers in agreement by hand, and it still scales with the
    /// tank, since the sprite does.
    ///
    /// It began under the sprite's own size, which put the entire field *inside*
    /// the silhouette and read as sparks stuck to the artwork rather than as a
    /// charge in the water around it.
    ///
    /// **This moves with `makeElectricSpark`'s birth rate and neither should be
    /// changed alone.** The rate is particles per second, so what is read on
    /// screen is that rate over the area this defines; reaching further without
    /// raising the rate spreads the same sparks thinner and looks like the
    /// effect weakening rather than growing.
    static let reach: CGFloat = 0.4

    /// The spark field around a creature drawn at `creatureSize`: the sprite, grown by
    /// the same reach on every side. The value for the aura's
    /// `particlePositionRange`.
    public static func field(around creatureSize: CGSize) -> CGVector {
        let margin = creatureSize.width * reach
        return CGVector(dx: creatureSize.width + margin * 2, dy: creatureSize.height + margin * 2)
    }
}
