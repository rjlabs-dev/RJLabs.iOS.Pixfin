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
/// Owns the long-press detail sheet presentation — `.sheet(item:)` scopes
/// through `state.creatureDetail`, the `@Presents` slot inside the
/// simulation reducer.
public struct CreatureSimulationView: View {

    @Bindable var store: StoreOf<CreatureSimulationFeature>

    /// `@State` holds the scene across redraws so we don't recreate the
    /// SpriteKit world on every SwiftUI update — `SpriteView(scene:)`
    /// receives the same instance each render and the scene's render loop
    /// stays continuous.
    @State private var scene = TankScene()

    public init(store: StoreOf<CreatureSimulationFeature>) {
        self.store = store
    }

    public var body: some View {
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(creatureAccessibilityLabel)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier(AccessibilityID.Tank.creatureScene)
        .sheet(
            item: $store.scope(
                \.creatureDetail,
                action: \.creatureDetail
            )
        ) { childStore in
            CreatureDetailView(store: childStore)
        }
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
}
#endif
