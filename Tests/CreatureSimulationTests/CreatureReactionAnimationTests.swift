#if canImport(SpriteKit)
import SpriteKit
import Testing

@testable import CreatureSimulation

/// The slack between each reaction's animation and the window that holds it.
///
/// `Reaction.duration` is how long the swim stays frozen - in the tank, the reducer's
/// timer; in `CreatureShowcaseScene`, the scene's own clock - and each value is meant
/// to be the animation's length plus a margin, because the timer and the action run on
/// independent timelines and the action starts a frame after the flag. With too little
/// slack the swim takes the creature back while the action is still returning it to
/// rest, and the creature visibly glides home from wherever it was cut off.
///
/// Until now the pairing lived only in a comment listing the action lengths, which is
/// exactly the kind of number that goes stale the first time an animation is tuned.
@MainActor
struct CreatureReactionAnimationTests {

    /// The smallest margin the durations were written against.
    private static let minimumMargin: TimeInterval = 0.2

    @Test("every reaction's window outlasts its animation by the margin", arguments: Reaction.allCases)
    func windowOutlastsAnimation(reaction: Reaction) {
        let animation = CreatureReactionAnimation.action(for: reaction, vent: .rear).duration
        let components = reaction.duration.components
        let window = TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
        #expect(
            animation + Self.minimumMargin <= window + 0.000_1,
            "\(reaction) animates for \(animation)s inside a \(window)s window"
        )
    }

    /// The fart's recoil is the only action that reads the vent. Every vent has to fit
    /// the same window, since the window is chosen per reaction and not per sprite.
    @Test("the fart's recoil fits its window whichever way the plume leaves")
    func fartRecoilFitsForEveryVent() {
        let components = Reaction.fart.duration.components
        let window = TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
        for vent in [TankScene.FartVent.rear, .above, .below] {
            let animation = CreatureReactionAnimation.action(for: .fart, vent: vent).duration
            #expect(animation + Self.minimumMargin <= window + 0.000_1, "\(vent)")
        }
    }

    /// A long press on the squid releases ink while it holds, as its showcase hold does; every
    /// other creature releases bubbles from its vent. The tank once streamed bubbles for every
    /// creature.
    @Test("a long press on the squid inks; on any other creature it bubbles")
    func holdPlume() {
        #expect(TankScene.holdPlume(speciesID: "giant-squid", vent: .rear) == .ink)
        #expect(TankScene.holdPlume(speciesID: "goldfish", vent: .rear) == .bubbles(.rear))
        #expect(TankScene.holdPlume(speciesID: "goldfish", vent: .above) == .bubbles(.above))
        #expect(TankScene.holdPlume(speciesID: nil, vent: .below) == .bubbles(.below))
    }
}
#endif
