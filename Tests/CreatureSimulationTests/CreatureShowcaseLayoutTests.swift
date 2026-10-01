#if canImport(SpriteKit)
import AppDependencies
import Models
import SwiftUI
import Testing

@testable import CreatureSimulation

/// Where a showcase rests its creatures.
///
/// The live scene cannot be captured by a snapshot, so the baselines draw a SwiftUI
/// stand-in instead - and both read this layout. That makes this arithmetic the only
/// thing tying what a baseline shows to what the scene draws, which is why it is
/// asserted here rather than trusted.
@MainActor
struct CreatureShowcaseLayoutTests {

    @Test("the content area is the bounds less the insets left for motion")
    func contentRectHonoursInsets() {
        let insets = EdgeInsets(top: 140, leading: 96, bottom: 40, trailing: 96)
        let bounds = CGSize(width: 534, height: 350)
        let content = CreatureShowcaseLayout.contentRect(in: bounds, insets: insets)
        let expected = CGRect(x: 96, y: 140, width: 342, height: 170)
        #expect(content == expected)
    }

    @Test("insets wider than the bounds leave an empty content area rather than a negative one")
    func contentRectNeverGoesNegative() {
        let insets = EdgeInsets(top: 100, leading: 100, bottom: 100, trailing: 100)
        let content = CreatureShowcaseLayout.contentRect(in: CGSize(width: 50, height: 50), insets: insets)
        #expect(content.width == CGFloat.zero)
        #expect(content.height == CGFloat.zero)
    }

    @Test("a unit frame maps into the content area, not the whole view")
    func slotIsRelativeToContent() {
        let content = CGRect(x: 96, y: 140, width: 342, height: 170)
        let slot = CreatureShowcaseLayout.slot(
            for: CGRect(x: 0.5, y: 0.25, width: 0.5, height: 0.5),
            in: content
        )
        let expected = CGRect(x: 267, y: 182.5, width: 171, height: 85)
        #expect(slot == expected)
    }

    @Test("a wide sprite is bound by the slot's width, a tall one by its height")
    func restingSizeIsAspectFit() {
        let slot = CGSize(width: 150, height: 100)

        let wide = CreatureShowcaseLayout.restingSize(for: CGSize(width: 1560, height: 365), in: slot)
        let expectedWideWidth: CGFloat = 150
        #expect(abs(wide.width - expectedWideWidth) < 0.000_1)
        #expect(abs(wide.width / wide.height - 1560 / 365) < 0.000_1)

        let tall = CreatureShowcaseLayout.restingSize(for: CGSize(width: 490, height: 1030), in: slot)
        let expectedTallHeight: CGFloat = 100
        #expect(abs(tall.height - expectedTallHeight) < 0.000_1)
        #expect(abs(tall.width / tall.height - 490 / 1030) < 0.000_1)
    }

    @Test("a creature rests aspect-fit and centred in its slot")
    func restingRectIsCentredInTheSlot() {
        let content = CGRect(x: 96, y: 140, width: 342, height: 170)
        let frame = CGRect(x: 0.5, y: 0.25, width: 0.5, height: 0.5)
        let imageSize = CGSize(width: 1560, height: 365)
        let slot = CreatureShowcaseLayout.slot(for: frame, in: content)
        let size = CreatureShowcaseLayout.restingSize(for: imageSize, in: slot.size)

        let rest = CreatureShowcaseLayout.restingRect(for: imageSize, frame: frame, in: content)
        #expect(abs(rest.width - size.width) < 0.000_1)
        #expect(abs(rest.height - size.height) < 0.000_1)
        #expect(abs(rest.midX - slot.midX) < 0.000_1)
        #expect(abs(rest.midY - slot.midY) < 0.000_1)
    }

    @Test("nothing to measure draws nothing")
    func degenerateSizesRestAtZero() {
        #expect(CreatureShowcaseLayout.restingSize(for: .zero, in: CGSize(width: 100, height: 100)) == CGSize.zero)
        #expect(CreatureShowcaseLayout.restingSize(for: CGSize(width: 100, height: 100), in: .zero) == CGSize.zero)
    }

    // MARK: The float's room

    /// A view barely larger than its creature - the paywall's walk page, whose tank is a little
    /// over a hundred points - leaves it the float's reach in its insets, so it floats in the
    /// water rather than against the glass. The reach has to be exactly what the swim travels:
    /// less and the creature brushes the glass, more and it is drawn smaller than it need be.
    @Test("the float's reach is as far as the swim carries every creature, and no further")
    func floatReachIsTheSwimsTravel() {
        for species in BundledSpeciesRepository().allSpecies() {
            let reach = CreatureShowcaseView.floatReach(of: species, reduceMotion: false)
            let swim = CreatureShowcaseScene.swimParams(for: species, reduceMotion: false)
            // Several whole cycles of every profile, finely enough to land on each peak.
            let poses = (0...2_000).map { step in
                TankScene.swimPose(params: swim, time: Double(step) * 0.01, verticalOffset: 0)
            }
            let farthestX = poses.map { abs($0.position.x) }.max() ?? 0
            let farthestY = poses.map { abs($0.position.y) }.max() ?? 0

            #expect(farthestX <= reach.width + 0.000_1, "\(species.id)")
            #expect(farthestY <= reach.height + 0.000_1, "\(species.id)")
            #expect(reach.width - farthestX < 0.01, "\(species.id)")
            #expect(reach.height - farthestY < 0.01, "\(species.id)")
        }
    }
}
#endif
