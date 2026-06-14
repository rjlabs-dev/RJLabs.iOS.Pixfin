#if canImport(SpriteKit)
import ComposableArchitecture
import CreatureDetail
import SharedUI
import SpriteKit
import SwiftUI

/// SwiftUI wrapper that embeds the SpriteKit `TankScene` over a
/// SwiftUI-rendered gradient backdrop and bridges the scoped
/// `CreatureSimulationFeature` store down to the scene's weak ref.
///
/// **Why the gradient lives in SwiftUI, not SpriteKit.** SwiftUI's
/// `LinearGradient` handles vertical-gradient rendering deterministically
/// across device orientations and refresh cycles. Generating the same
/// gradient via `CGContext.drawLinearGradient` + `SKTexture` produced
/// orientation/aspect artifacts (the gradient appeared rotated and
/// flickered between frames) because SpriteKit's texture coordinate
/// origin and UIKit's image origin disagree. Splitting the layers keeps
/// SpriteKit responsible only for the dynamic content (creature node,
/// particle emitters, future scenery + parallax) where its render loop
/// shines, and SwiftUI handles the static-per-keyframe backdrop.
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
        ZStack {
            backdrop
            SpriteView(
                scene: scene,
                preferredFramesPerSecond: 60,
                options: [.shouldCullNonVisibleNodes, .allowsTransparency]
            )
            // `.allowsTransparency` MUST be in the options at init time —
            // setting `view.allowsTransparency` after the fact in
            // `didMove(to:)` is too late and the SpriteView renders
            // opaque-black, hiding the SwiftUI gradient underneath.
            // The scene's `backgroundColor = .clear` then lets the
            // gradient show through.
        }
        .onAppear {
            // Wire the store the first time the view appears. The
            // scene's weak `store` ref means re-appearance after a
            // background → foreground transition picks back up
            // automatically (the store is still alive in the parent).
            scene.store = store
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(creatureAccessibilityLabel)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier(AccessibilityID.Tank.creatureScene)
        .sheet(
            item: $store.scope(
                state: \.creatureDetail,
                action: \.creatureDetail
            )
        ) { childStore in
            CreatureDetailView(store: childStore)
        }
    }

    /// SwiftUI vertical gradient driven by the active keyframe's gradient
    /// stops + hue shift. Falls back to a flat tint if no keyframe is
    /// available (no journey loaded yet — brief window during state
    /// transitions).
    private var backdrop: some View {
        LinearGradient(
            colors: backdropColors,
            startPoint: .top,
            endPoint: .bottom
        )
        .hueRotation(.degrees(store.activeKeyframe?.hueShiftDegrees ?? 0))
    }

    /// Resolves the keyframe's gradient color asset ids against the
    /// SharedUI bundle. The ids are asset-catalog names like
    /// `Theme.Freshwater.Stop1`; SharedUI ships every theme's stops with
    /// both light and dark variants so this lookup is mode-aware.
    private var backdropColors: [Color] {
        guard let ids = store.activeKeyframe?.gradientColorIDs, !ids.isEmpty else {
            return [Color.teal.opacity(0.4), Color.teal.opacity(0.2)]
        }
        return ids.map { Color($0, bundle: .sharedUI) }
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
