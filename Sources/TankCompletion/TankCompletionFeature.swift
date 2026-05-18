import Analytics
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// The post-completion celebration screen, pushed onto the Home tab's
/// navigation stack when the user taps "Celebrate" on the completed tank
/// scene. Renders the just-archived creature as a portrait card (mirroring
/// the gallery detail surface) over an aquatic-bloom accent, with the
/// "Start a new tank" CTA.
///
/// Archiving is automatic at the completion instant — by the time this
/// screen appears the `GalleryRecord` already exists, so this feature is
/// pure presentation plus the start-new delegate. It is presented by being
/// pushed, so it carries no close button: the system back chevron returns
/// to the bloomed completed scene, which is itself the relaunch landing
/// state.
@Reducer
public struct TankCompletionFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let record: GalleryRecord

        public init(record: GalleryRecord) {
            self.record = record
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case startNewTankTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// User wants to begin the next tank. The parent
        /// `TankNavigationStackFeature` collapses this screen off the path
        /// and kicks off the theme → journey → species → naming flow.
        case startNewTankRequested
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { _, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                return .none

            case .startNewTankTapped:
                return .send(.delegate(.startNewTankRequested))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.tankCompletion),
                    .track(.init(
                        id: .tankCompletionCelebrationViewed,
                        properties: [
                            .tankOrdinal:    .int(state.record.tankOrdinal),
                            .speciesId:      .string(state.record.species.id),
                            .theme:          .string(state.record.theme.analyticsName),
                            .daysToComplete: .int(state.record.daysToComplete),
                        ]
                    )),
                ]

            case .startNewTankTapped:
                return [.track(.init(id: .tankCompletionStartNewTapped))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct TankCompletionView: View {

    @Bindable var store: StoreOf<TankCompletionFeature>

    public init(store: StoreOf<TankCompletionFeature>) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            TankCompletionContent(
                record: store.record,
                onStartNewTapped: { store.send(.startNewTankTapped) }
            )
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .background(.background)
        .navigationTitle(Text(verbatim: store.record.creatureName))
        .navigationBarTitleDisplayMode(.inline)
        .onLoad { store.send(.onLoad) }
    }
}

/// Inner content block extracted from `TankCompletionView` so snapshot tests
/// render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s lack of intrinsic height. `internal` so
/// `@testable import TankCompletion` reaches it.
struct TankCompletionContent: View {

    let record: GalleryRecord
    let onStartNewTapped: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            header
            hero
            statsGrid
            startNewButton
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("TankCompletion.Header", bundle: .module)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("TankCompletion.Subtitle", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The species's terminal (mature) stage — what the creature looks like
    /// at completion. Clamped accessor so a malformed stage list still
    /// resolves rather than crashing.
    private var matureStage: GrowthStage {
        record.species.growthStage(
            forWaterSegment: max(0, record.species.stageCount - 1)
        )
    }

    private var hero: some View {
        ZStack {
            LinearGradient(
                colors: record.theme.galleryGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            AquaticBloomOverlay(theme: record.theme)
            creatureSprite
        }
        .frame(height: 240)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: record.creatureName)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
                Text(verbatim: record.species.scientificName)
                    .font(.subheadline.italic())
                    .foregroundStyle(.white.opacity(0.85))
                    .shadow(radius: 2)
            }
            .padding(20)
        }
    }

    /// Prefers the real bundled mature-stage sprite; falls back to the
    /// species' SF Symbol only when the imageset hasn't shipped. The two
    /// paths need different render modifiers (a resizable PNG vs. a
    /// templated symbol), so the branch lives here rather than behind a
    /// single `Image`-returning atlas call.
    @ViewBuilder
    private var creatureSprite: some View {
        if let sprite = CreatureSpriteAtlas.spriteImage(
            for: record.species,
            stage: matureStage
        ) {
            Image(uiImage: sprite)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 210, maxHeight: 180)
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        } else {
            CreatureSpriteAtlas.image(for: record.species)
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private var statsGrid: some View {
        HStack(spacing: 12) {
            StatCell(
                value: String(record.daysToComplete),
                labelKey: "TankCompletion.Stat.Days"
            )
            StatCell(
                value: String(record.totalSteps),
                labelKey: "TankCompletion.Stat.Steps"
            )
            StatCell(
                value: String(record.totalWaterLogs),
                labelKey: "TankCompletion.Stat.WaterLogs"
            )
        }
    }

    private var startNewButton: some View {
        Button(action: onStartNewTapped) {
            Text("TankCompletion.CTA.StartNew", bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}

/// Theme-tinted bloom layered over the hero gradient: a bright central
/// glow + concentric glow rings + a rising bubble burst behind the mature
/// creature. Intentionally static (single-frame): the *animated* bloom is
/// the in-scene SpriteKit flourish on the completed tank scene; this pushed
/// screen is the portrait payoff, so the overlay is a strong but still
/// composition — which also keeps the snapshot deterministic.
private struct AquaticBloomOverlay: View {

    let theme: SpeciesTheme

    /// Theme flavor for the inner glow ring. Sourced from the theme's
    /// lightest gallery-gradient stop (an asset-catalog color with Light +
    /// Dark variants) so there are no raw RGB literals in code — the bright
    /// central bloom is system `.white`, which carries the visibility while
    /// this asset tint supplies the per-biome hint.
    private var ringTint: Color {
        theme.galleryGradientColors.first ?? .white
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let dim = min(w, h)
            ZStack {
                // Bright central bloom behind the creature. White over the
                // theme gradient screens to a luminous celebratory glow on
                // every biome.
                RadialGradient(
                    colors: [.white.opacity(0.85), .white.opacity(0.20), .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: dim * 0.66
                )
                .blendMode(.screen)

                // Concentric glow rings — inner one carries the theme tint.
                Circle()
                    .stroke(ringTint.opacity(0.95), lineWidth: 5)
                    .frame(width: dim * 0.64, height: dim * 0.64)
                    .blur(radius: 5)
                Circle()
                    .stroke(.white.opacity(0.60), lineWidth: 2)
                    .frame(width: dim * 0.92, height: dim * 0.92)
                    .blur(radius: 3)

                // Rising bubble burst — clearly visible, soft-rimmed.
                ForEach(Self.bubbles) { bubble in
                    Circle()
                        .fill(.white.opacity(bubble.opacity))
                        .overlay(
                            Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1)
                        )
                        .frame(width: bubble.size, height: bubble.size)
                        .position(x: w * bubble.x, y: h * bubble.y)
                        .blur(radius: 0.5)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private struct Bubble: Identifiable {
        let id: Int
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let opacity: Double
    }

    // Fixed positions so the snapshot stays stable across runs; clustered
    // around the creature and rising, so it reads as a celebratory burst.
    private static let bubbles: [Bubble] = [
        .init(id: 0, x: 0.20, y: 0.74, size: 16, opacity: 0.70),
        .init(id: 1, x: 0.31, y: 0.40, size: 10, opacity: 0.60),
        .init(id: 2, x: 0.72, y: 0.66, size: 22, opacity: 0.65),
        .init(id: 3, x: 0.83, y: 0.32, size: 13, opacity: 0.55),
        .init(id: 4, x: 0.54, y: 0.18, size:  9, opacity: 0.55),
        .init(id: 5, x: 0.66, y: 0.84, size: 15, opacity: 0.60),
        .init(id: 6, x: 0.42, y: 0.60, size:  7, opacity: 0.50),
        .init(id: 7, x: 0.12, y: 0.46, size: 11, opacity: 0.55),
    ]
}

private struct StatCell: View {

    let value: String
    let labelKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: value)
                .font(.title2.bold())
                .monospacedDigit()
            Text(labelKey, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
