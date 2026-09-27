import AppDependencies
import ComposableArchitecture
import Models
import Progression
import SharedUI
import SwiftUI

/// Read-only glance at the active tank: the creature at its current stage, its
/// name, today's walk as a ring with the tank's steps as a thin bar under it, and a
/// "Day N · stage" caption. The steps are read through the same
/// `ProgressionBudgets` rules the phone uses, so the two surfaces can't drift.
///
/// **A ring for today and a bar for the tank**, the tank screen's own grammar and
/// the Lock Screen's. The ring is SharedUI's `TankAccessory.Ring`, the one the
/// circular complication and the Lock Screen's circular widget draw: today's walk,
/// filling toward the day's goal, with a check once it is met. It used to be the
/// tank's steps, which take a week or more to fill, so the only ring on the wrist
/// was one nobody could close in a day.
///
/// **With no walk to draw, what it drew before there was one.** Today's walk exists
/// only for a running tank whose phone has read one, so a finished tank, no step
/// access and a fresh install before its first read keep the tank's ring, and no
/// bar: the ring already is the tank.
///
/// Drawn from `glance`, the phone's snapshot carried onto the wrist's own clock, so
/// the day and today's ring turn over at midnight here too, rather than whenever
/// the phone next pushes.
///
/// The whole watch app, now that the log-water page beside it has gone.
struct TankGlancePage: View {

    let store: StoreOf<WatchAppFeature>

    var body: some View {
        let snapshot = store.glance
        if let tank = snapshot.tank {
            glance(tank: tank, snapshot: snapshot)
        } else {
            emptyState
        }
    }

    private func glance(tank: Tank, snapshot: WatchTankSnapshot) -> some View {
        let species = tank.companionSpecies
        // The stage the phone draws: the growth segment the tank's steps have
        // reached.
        let stage = species.growthStage(at: snapshot.stageIndex)
        // Continuous rather than in whole-segment jumps, so a short walk still
        // moves the tank's ring or bar. The segment crossings remain the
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

            TankAccessory.Ring(walk: snapshot.dailyWalk, tankFraction: stepsFraction)

            // The tank's bar sits on its own caption, closer to it than to the
            // ring, so the bar, the day and the stage read as one thing: the tank.
            VStack(spacing: Layout.barCaptionSpacing) {
                if snapshot.dailyWalk != nil {
                    tankBar(stepsFraction)
                }
                caption(stage: stage, dayNumber: snapshot.dayNumber)
            }
        }
        .padding(.horizontal, 8)
    }

    /// The tank's steps as a thin green bar, while the ring above is today's walk:
    /// the system's linear progress bar, as the rectangular complication draws the
    /// tank's, with no glyph, since the walking figure is the ring's.
    ///
    /// **It fits the smallest watch.** The bar and its gap add 8 pt, which brings the
    /// glance to about 156 pt on the 40 mm watch - a 54 pt creature, the 42 pt ring
    /// the circular family has there, and a line each of the watch's headline and
    /// caption type - on a display 197 pt tall with the time across its top.
    ///
    /// A set width rather than the page's: a bar across the whole watch outweighs
    /// the ring it sits under, and one as wide as the caption would change length
    /// with the language.
    private func tankBar(_ fraction: Double) -> some View {
        ProgressView(value: fraction)
            .tint(.green)
            .frame(width: Layout.barWidth)
            .tankProgressAccessibility(fraction)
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

    private enum Layout {
        /// The tank's bar: about twice the ring above it, and well inside the 40 mm
        /// watch's 146 pt between its margins.
        static let barWidth: CGFloat = 96
        /// Between the tank's bar and its caption: less than the page's 6 pt, so
        /// the two sit together.
        static let barCaptionSpacing: CGFloat = 4
    }
}
