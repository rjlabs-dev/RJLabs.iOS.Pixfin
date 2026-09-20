import AppDependencies
import ComposableArchitecture
import Models
import Progression
import SharedUI
import SwiftUI

/// Read-only glance at the active tank — the creature at its current stage, the
/// steps progress ring (derived from the snapshot via the same
/// `ProgressionBudgets` rules the phone uses, so the two surfaces can't drift),
/// and a "Day N · stage" caption.
///
/// The whole watch app, now that the log-water page beside it has gone.
struct TankGlancePage: View {

    let store: StoreOf<WatchAppFeature>

    var body: some View {
        if let tank = store.snapshot.tank {
            glance(tank: tank, snapshot: store.snapshot)
        } else {
            emptyState
        }
    }

    private func glance(tank: Tank, snapshot: WatchTankSnapshot) -> some View {
        let species = tank.companionSpecies
        // The stage the phone draws: steps walked on the growth segments,
        // floored by the stage the tank has reached.
        let stage = species.growthStage(at: snapshot.stageIndex)
        // The ring fills continuously rather than in whole-segment jumps, so a
        // short walk still moves it. The segment crossings remain the
        // milestones (they pick the growth stage).
        let stepsFraction = ProgressionBudgets.stepsFraction(
            stepDelta: snapshot.tankStepDelta,
            tankOrdinal: tank.tankOrdinal
        )

        return VStack(spacing: 6) {
            sprite(species: species, stage: stage, variantID: tank.variantID)
                .frame(height: 54)

            Group {
                if tank.companionName.isEmpty {
                    species.displayNameText
                } else {
                    Text(verbatim: tank.companionName)
                }
            }
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            ring(value: stepsFraction, icon: "figure.walk", tint: .green)

            caption(stage: stage, dayNumber: snapshot.dayNumber)
        }
        .padding(.horizontal, 8)
    }

    /// The creature, from the phone rather than from a bundled catalog.
    ///
    /// `species.image(.stage(_:))` - what every iOS surface calls - is always
    /// `nil` on watchOS: the art catalog is 93 MB compiled and a watchOS
    /// variant may not exceed 75 MB after thinning, so `CreatureArt` is
    /// excluded from the watch build entirely. The phone transfers the single
    /// sprite for the current species and stage over WatchConnectivity and it
    /// is read back from `CreatureSpriteCache` here.
    ///
    /// The key is compared against `store.cachedSpriteKey` rather than trusting
    /// the cache on its own for two reasons: the cached file is invisible to
    /// SwiftUI, so the state read is what re-renders the glance the moment a
    /// transfer lands; and immediately after a stage advance the cache still
    /// holds the *previous* stage, where drawing it would quietly show the
    /// wrong creature. The placeholder covers that gap, which lasts as long as
    /// one file transfer.
    ///
    /// The catalog branch in the middle is never taken on a watch and is not
    /// dead code: this page is also mounted on the iOS host, by
    /// `TankGlanceShowcase` for the App Store deck's watch frames and onboarding's
    /// home-screen page, and by the watch-page snapshot tests. None of them seeds a
    /// cached sprite key, so the first branch never matches, but all of them run in
    /// a process that links `CreatureArt`, so without this one the marketing
    /// frames, onboarding and the baselines would render an SF Symbol where the
    /// creature belongs.
    @ViewBuilder
    private func sprite(species: Species, stage: GrowthStage, variantID: String?) -> some View {
        if store.cachedSpriteKey == CreatureSpriteKey.make(species: species, stage: stage, variantID: variantID),
           let art = CreatureSpriteCache.image(species: species, stage: stage, variantID: variantID) {
            Image(uiImage: art).resizable().scaledToFit()
        } else if let art = species.image(.stage(stage), variant: variantID) {
            art.resizable().scaledToFit()
        } else {
            Image(systemName: species.symbolPlaceholder)
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private func ring(value: Double, icon: String, tint: Color) -> some View {
        Gauge(value: value, in: 0...1) {
            Image(systemName: icon)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(tint)
    }

    private func caption(stage: GrowthStage, dayNumber: Int) -> some View {
        // Stage display names live in SharedUI's catalog (the same source the
        // Encyclopedia + iOS mood label use), so resolve against `.sharedUI`.
        // Interpolated as a `Text` rather than a resolved `String`:
        // `String(localized:)` reads the process language, not the environment
        // locale, so the name would stay English inside a Japanese render.
        Text(
            "WatchApp.Glance.DayStage \(dayNumber) \(Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI))",
            bundle: .module
        )
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "fish")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.hierarchical)
            Text("WatchApp.Glance.Empty", bundle: .module)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}
