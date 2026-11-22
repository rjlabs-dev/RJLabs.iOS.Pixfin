#if canImport(SpriteKit)
import ComposableArchitecture
import CreatureDetail
import SharedUI
import SpriteKit
import SwiftUI

/// SwiftUI wrapper that embeds the creature-only SpriteKit `TankScene` and
/// bridges the scoped `CreatureSimulationFeature` store down to the scene's
/// weak ref.
///
/// **Transparent by design.** The scene renders only the far-plane depth layer
/// and the central creature over a clear background; the themed gradient +
/// ambient particle field live in `TankBackgroundView`, which the Tank feature
/// composites *behind* this view. So this view is a transparent overlay — never
/// mount it without a background beneath it. (The gradient stays in SwiftUI, not
/// SpriteKit, because `LinearGradient` renders vertical gradients
/// deterministically across orientations where a `CGContext` + `SKTexture` route
/// produced rotation/flicker artifacts; that gradient now lives in the shared
/// `TankBackgroundView` component.)
///
/// Owns the creature detail sheet presentation. `.sheet(item:)` scopes
/// through `state.creatureDetail`, the `@Presents` slot inside the
/// simulation reducer.
public struct CreatureSimulationView: View {

    @Bindable var store: StoreOf<CreatureSimulationFeature>
    @Environment(\.pixfinTankIsNight) private var isNight

    /// `@State` holds the scene across redraws so we don't recreate the
    /// SpriteKit world on every SwiftUI update — `SpriteView(scene:)`
    /// receives the same instance each render and the scene's render loop
    /// stays continuous.
    @State private var scene = TankScene()

    #if DEBUG
    /// Where the scene draws its creature while a screenshot pose holds it still, which the
    /// overlay below turns into an accessibility element the capture can read.
    @State private var posedCreature = PosedCreatureFrame()
    #endif

    public init(store: StoreOf<CreatureSimulationFeature>) {
        self.store = store
    }

    public var body: some View {
        let bubbleHoldStartedAt = store.bubbleHoldStartedAt
        SpriteView(
            scene: scene,
            preferredFramesPerSecond: 60,
            options: [.shouldCullNonVisibleNodes, .allowsTransparency]
        )
        // `.allowsTransparency` MUST be in the options at init time — setting
        // `view.allowsTransparency` after the fact in `didMove(to:)` is too late
        // and the SpriteView renders opaque-black, hiding the `TankBackgroundView`
        // gradient + particles beneath it. The scene's `backgroundColor = .clear`
        // then lets that background show through.
        .onAppear {
            // Wire the store the first time the view appears. The
            // scene's weak `store` ref means re-appearance after a
            // background → foreground transition picks back up
            // automatically (the store is still alive in the parent).
            scene.store = store
            scene.farPlaneOpacity = isNight ? 0.25 : 1
            #if DEBUG
            scene.posedCreatureFrame = posedCreature
            #endif
        }
        .onChange(of: isNight) { _, isNight in
            scene.farPlaneOpacity = isNight ? 0.25 : 1
        }
        .sensoryFeedback(trigger: store.activeReaction) { _, reaction in
            guard reaction != nil, store.isVisible else { return nil }
            return BubbleHoldFeedback.milestoneFeedback
        }
        .background {
            bubbleHoldFeedback(startedAt: bubbleHoldStartedAt)
        }
        // The scene reports its OWN rect for the creature's vertical centring.
        // The Tank screen used to report this from an invisible slot standing
        // where the scene would be - a different view, in a different part of the
        // hierarchy, whose rect can differ from this one's for reasons nothing
        // surfaces (safe-area handling, most obviously, since the slot sits inside
        // safe-area-respecting phase content while this is mounted full-bleed a
        // level up). Any difference landed straight on the creature's resting
        // position with no symptom but a slightly off-centre fish.
        .onGeometryChange(for: CGFloat.self) {
            $0.frame(in: .global).midY
        } action: { store.send(.sceneMidYChanged($0)) }
        .onGeometryChange(for: CGFloat.self) {
            $0.frame(in: .global).midX
        } action: { store.send(.sceneMidXChanged($0)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(creatureAccessibilityLabel)
        // The stage the creature is drawn at: the one place it is still written on the tank
        // now that the day line is gone (the UI tests read the walk through the stages here).
        .accessibilityValue(creatureStageText)
        // A tap on the creature opens its details, so the scene is a button for VoiceOver,
        // activated the same way: the creature swims, and a tap at the scene's centre may
        // miss it.
        .accessibilityAddTraits([.isImage, .isButton])
        .accessibilityHint(Text("CreatureSimulation.AccessibilityHint", bundle: .module))
        .accessibilityAction { store.send(.creatureTapped) }
        .accessibilityIdentifier(AccessibilityID.Tank.creatureScene)
        #if DEBUG
        // Outside the scene's own element, which ignores its children, so this one is a
        // sibling a capture can find.
        .overlay { posedCreatureElement }
        #endif
        .sheet(
            item: $store.scope(
                \.creatureDetail,
                action: \.creatureDetail
            )
        ) { childStore in
            CreatureDetailView(store: childStore)
        }
    }

    private func bubbleHoldFeedback(startedAt: Date?) -> some View {
        TimelineView(.animation(paused: startedAt == nil)) { context in
            let elapsed = startedAt.map { context.date.timeIntervalSince($0) } ?? 0
            Color.clear
                .sensoryFeedback(trigger: BubbleHoldFeedback.tick(afterElapsed: elapsed)) { old, new in
                    new > old ? BubbleHoldFeedback.milestoneFeedback : nil
                }
        }
        .sensoryFeedback(trigger: startedAt) { _, startedAt in
            startedAt.map { _ in BubbleHoldFeedback.milestoneFeedback }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Compose a meaningful accessibility label from the active tank's
    /// creature name + species. Falls back to a generic label before the
    /// tank is loaded so VoiceOver users still hear a non-empty label.
    private var creatureAccessibilityLabel: Text {
        if let tank = store.currentTank {
            return Text(verbatim: "\(tank.companionName), \(tank.companionSpecies.scientificName)")
        }
        return Text("CreatureSimulation.AccessibilityLabel.Empty", bundle: .module)
    }

    /// The stage the creature is drawn at, localized from SharedUI's catalog. A `Text` built
    /// from the key as a variable, so it resolves in the view's locale.
    private var creatureStageText: Text {
        guard let species = store.currentTank?.companionSpecies else { return Text(verbatim: "") }
        return Text(LocalizedStringKey(species.growthStage(at: store.stageIndex).nameKey), bundle: .sharedUI)
    }

    #if DEBUG
    /// An invisible element exactly over the posed creature, for the App Store capture to
    /// read the creature's frame from. Nothing is drawn and nothing is hit: it exists only
    /// in the accessibility tree, and only while a screenshot pose has reported a frame.
    @ViewBuilder
    private var posedCreatureElement: some View {
        if let frame = posedCreature.frame {
            Color.clear
                .frame(width: frame.width, height: frame.height)
                .accessibilityElement()
                .accessibilityLabel(creatureAccessibilityLabel)
                .accessibilityIdentifier(AccessibilityID.Tank.creature)
                .position(x: frame.midX, y: frame.midY)
                .allowsHitTesting(false)
        }
    }
    #endif
}

#if DEBUG
/// Where the scene draws its creature while a screenshot pose holds it still, in the
/// scene view's own points: written by `TankScene`, read by the wrapper view.
@MainActor
@Observable
final class PosedCreatureFrame {
    var frame: CGRect?
}
#endif
#endif
