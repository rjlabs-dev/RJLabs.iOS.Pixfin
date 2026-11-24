import AppDependencies
import Models
import Progression
import SharedUI
import SwiftUI
import UIKit
import WidgetKit

/// Renders the home-screen tank widget for whichever family the system asks
/// for. System families (small/medium/large, the iPad-only extra-large and
/// iOS 27's extra-large portrait for iPhone) draw the creature sprite over the tank's own water (`GlanceWaterBackdrop`)
/// with the tank's steps bar, today's walk under it, and a "Day N · stage"
/// caption; accessory families (lock-screen) lean on gauges + text, which
/// survive the system monochrome tint (a full-colour sprite would desaturate
/// to a silhouette). Those three are SharedUI's `TankAccessory` views, which
/// the watch face's complication draws too, so the Lock Screen and the wrist
/// say today's walk one way.
///
/// All progress math comes from `ProgressionBudgets` - the same rules the home
/// tab and watch complication use - so the surfaces can never drift. Today's
/// walk is the snapshot's own (`WatchTankSnapshot.dailyWalk`), already carried
/// onto the entry's day by the provider, so the view draws it as it draws the
/// day counter: as it is.
struct TankWidgetView: View {

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetContentMargins) private var contentMargins
    @Environment(\.showsWidgetContainerBackground) private var showsContainerBackground
    @Environment(\.widgetRenderingMode) private var renderingMode

    let entry: TankWidgetEntry

    var body: some View {
        content(
            for: family,
            particleInsets: contentMargins,
            showsParticles: showsContainerBackground && renderingMode == .fullColor
        )
        .containerBackground(for: .widget) { widgetBackground(for: family) }
        // Tap-through: opens the app to the tank tab and records
        // `widget_opened` with this family. The whole widget is the target.
        .widgetURL(WidgetFamilyKind(family).map(WidgetDeepLink.url(family:)))
    }

    /// Family-specific content, taking the family explicitly so snapshot tests
    /// can render a given family directly — the `\.widgetFamily` environment
    /// value is read-only, so it can't be injected via `.environment(_:_:)`.
    /// Particles share this layout pass so they can avoid the fitted creature,
    /// text and progress indicators, including wrapped names and captions.
    @ViewBuilder
    func content(
        for family: WidgetFamily,
        particleInsets: EdgeInsets = EdgeInsets(),
        showsParticles: Bool = true
    ) -> some View {
        Group {
            switch family {
            case .systemSmall:          small
            case .systemMedium:         medium
            case .systemLarge:          large
            case .systemExtraLarge:     extraLarge
            case .accessoryCircular:    circular
            case .accessoryRectangular: rectangular
            case .accessoryInline:      inline
            default:
                if family.isExtraLargePortrait {
                    extraLargePortrait(topInset: particleInsets.top)
                } else {
                    small
                }
            }
        }
        .backgroundPreferenceValue(WidgetParticleExclusionsKey.self) { exclusions in
            if showsParticles, let layer = particleLayer(for: family) {
                WidgetParticleBackground(
                    config: layer.config,
                    seed: layer.seed,
                    exclusions: exclusions,
                    insets: particleInsets
                )
            }
        }
    }

    /// Full-bleed widget background: the tank's own water behind the system
    /// families, Still Water when there is no tank, and clear behind the
    /// accessory families, where the lock screen shows through.
    ///
    /// The water is always the journey's dark palette, because every system
    /// family hardcodes white text over it (`GlanceWaterBackdrop` has the
    /// measurements; the watch glance draws the same water). The secondary
    /// lines below dropped an `.opacity(0.85)` for the same floor, and stay
    /// de-emphasised by size, which is what was carrying it anyway.
    ///
    /// The water goes inside `.containerBackground`. Particles are drawn behind
    /// the measured content and follow the same visibility: disabled when the
    /// system removes the container background or uses a monochrome/accented mode.
    @ViewBuilder
    func widgetBackground(for family: WidgetFamily) -> some View {
        switch family {
        case .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge:
            water(for: family)
        default:
            if family.isExtraLargePortrait {
                ZStack(alignment: .top) {
                    water(for: family)
                    if let sky = skyState {
                        skyBackground(sky)
                    }
                }
            } else {
                Color.clear
            }
        }
    }

    private func water(for family: WidgetFamily) -> some View {
        GlanceWaterBackdrop(
            water: entry.snapshot.glanceWater,
            textZones: textZone(for: family).zones,
            drawsParticles: false
        )
    }

    /// Where a system family draws its type, used to soften surface texture.
    /// Particle clearance uses the measured content above. Follows the layouts: the
    /// medium and extra-large tiles put their words in a column beside the
    /// creature, the small and large tiles above and below it, and the empty
    /// state centres its line on every tile.
    func textZone(for family: WidgetFamily) -> TankWidgetTextZone {
        guard entry.snapshot.tank != nil else { return .center }
        switch family {
        case .systemMedium, .systemExtraLarge:
            return .trailingColumn
        default:
            return family.isExtraLargePortrait && skyState != nil ? .belowSky : .bands
        }
    }

    private func particleLayer(for family: WidgetFamily) -> (config: ParticleConfig, seed: UInt64)? {
        switch family {
        case .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge:
            break
        default:
            guard family.isExtraLargePortrait else { return nil }
        }
        switch entry.snapshot.glanceWater {
        case let .journey(scene, _):
            guard let config = scene.keyframe.particleConfig else { return nil }
            return (config, StaticParticleField.seed(for: scene.journeyID))
        case .stillWater:
            return (
                AmbientScene.stillWater.particle,
                StaticParticleField.seed(for: GlanceWaterBackdrop.stillWaterSeedKey)
            )
        }
    }

    // MARK: - System families

    @ViewBuilder
    private var small: some View {
        if let metrics {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    nameLabel(metrics, font: .caption.weight(.semibold))
                    Spacer(minLength: 0)
                    Text("Widget.Day \(metrics.dayNumber)", bundle: .module)
                        .font(.caption2)
                }
                .widgetParticleExclusion()
                sprite(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let walk = metrics.walk {
                    // Today's ring ahead of the tank's bar: a ring for today and a bar
                    // for the tank, the tank screen's own grammar. No count beside it -
                    // this tile has no room for a second number - so VoiceOver gets the
                    // walk in words instead.
                    HStack(spacing: BarStyle.compact.spacing) {
                        walkRing(walk, style: .compact)
                            .dailyWalkAccessibility(walk)
                        miniBar(metrics.stepsFraction, tint: .green)
                    }
                    .widgetParticleExclusion()
                } else {
                    miniBar(metrics.stepsFraction, tint: .green)
                        .widgetParticleExclusion()
                }
            }
            .foregroundStyle(.white)
        } else {
            emptySystem()
        }
    }

    @ViewBuilder
    private var medium: some View {
        if let metrics {
            HStack(spacing: 14) {
                sprite(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Group {
                    if metrics.walk != nil {
                        // The first thing to go when the column runs out of height is
                        // the time left, never the name: a creature name on two lines,
                        // on a phone's smaller tile, leaves no room for the row's second
                        // line. `ViewThatFits` measures each column at its full width,
                        // so it knows how many lines the name takes there.
                        ViewThatFits(in: .vertical) {
                            mediumColumn(metrics, showsWalkStatus: true)
                            mediumColumn(metrics, showsWalkStatus: false)
                        }
                    } else {
                        mediumColumn(metrics, showsWalkStatus: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
        } else {
            emptySystem()
        }
    }

    private func mediumColumn(_ metrics: Metrics, showsWalkStatus: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            nameLabel(metrics, font: .headline)
                .widgetParticleExclusion()
            caption(metrics)
                .font(.caption)
                .widgetParticleExclusion()
            Spacer(minLength: 0)
            tankProgress(metrics, style: .compact, showsWalkStatus: showsWalkStatus)
                .widgetParticleExclusion()
        }
    }

    @ViewBuilder
    private var large: some View {
        if let metrics {
            VStack(spacing: 10) {
                VStack(spacing: 2) {
                    nameLabel(metrics, font: .title3.weight(.bold), alignment: .center)
                    caption(metrics)
                        .font(.subheadline)
                    switch entry.weather {
                    case let .current(weather):
                        // Apple's data only ever shows with Apple's mark; a picture's made-up
                        // reading has none to show.
                        if let mark = UIImage(data: weather.attributionMark) {
                            weatherReadout(weather, mark: mark)
                                .padding(.top, 4)
                        } else if weather.isIllustrative {
                            weatherReadout(weather, mark: nil)
                                .padding(.top, 4)
                        }
                    case .unavailable:
                        Text("Tank.Weather.Unavailable", bundle: .sharedUI)
                            .font(.caption)
                            .padding(.top, 4)
                    case .hidden:
                        EmptyView()
                    }
                }
                .widgetParticleExclusion()
                sprite(metrics)
                    .padding(.horizontal, Self.tallSpriteInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                tankProgress(metrics, style: .compact)
                    .widgetParticleExclusion()
            }
            .foregroundStyle(.white)
        } else {
            emptySystem()
        }
    }

    private func weatherReadout(_ weather: TankWidgetWeather, mark: UIImage?) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: weather.symbolName)
                    .accessibilityHidden(true)
                Text(weather.temperature, format: .measurement(
                    width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))
                ))
                .fontWeight(.semibold)
                Text(verbatim: weather.condition)
            }
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityElement(children: .combine)

            if let mark {
                Link(destination: weather.attributionURL) {
                    Image(uiImage: mark)
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 62, height: 12)
                }
                .accessibilityLabel(Text(verbatim: "Apple Weather"))
            }
        }
    }

    /// iPad-only. Roughly 2:1 (752×364 on a 13" iPad) - twice `large`'s width
    /// at about its height - so it takes `medium`'s side-by-side shape rather
    /// than a stretched `large`, with the creature given the whole left half.
    /// Everything is scaled up rather than padded out: at `large`'s type sizes
    /// this canvas reads as a small widget stranded in a big frame.
    @ViewBuilder
    private var extraLarge: some View {
        if let metrics {
            HStack(spacing: 28) {
                sprite(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(alignment: .leading, spacing: 12) {
                    nameLabel(metrics, font: .title.weight(.bold))
                        .widgetParticleExclusion()
                    caption(metrics)
                        .font(.title3)
                        .widgetParticleExclusion()
                    Spacer(minLength: 0)
                    tankProgress(metrics, style: .expanded)
                        .widgetParticleExclusion()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
        } else {
            emptySystem(symbolFont: .system(size: 64), textFont: .title2)
        }
    }

    /// iOS 27's extra-large tile for iPhone: the large tile's width, taller. With
    /// weather on, the extra height is the tank's own sky (`WeatherSkyBand`, drawn
    /// in the container background so it runs to the tile's edges), and the
    /// readout stands in its right-hand corner as it does over the tank: the
    /// temperature, the condition and Apple's mark. Under the waterline the tile is
    /// the large one's: the name and the day, the creature, the bar and today's walk.
    /// With weather off it is the large tile with room to spare, taken by the creature.
    ///
    /// `topInset` is WidgetKit's content margin, which the content sits inside and
    /// the sky does not: the readout's slot ends at the sky's waterline either way.
    @ViewBuilder
    private func extraLargePortrait(topInset: CGFloat) -> some View {
        if let metrics {
            VStack(spacing: 12) {
                if let sky = skyState {
                    skyReadout(sky)
                        // Clear of the sun or moon, which the sky draws at its left.
                        .padding(.leading, 100)
                        .padding(.bottom, Self.skyReadoutBottomGap)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .frame(height: max(0, WeatherSkyMetrics.standard.waterTop - topInset), alignment: .bottom)
                        // No particles over the sky, the content margin above it included.
                        .widgetParticleExclusion(clearance: topInset + 6)
                }
                VStack(spacing: 2) {
                    nameLabel(metrics, font: .title2.weight(.bold), alignment: .center)
                    caption(metrics)
                        .font(.subheadline)
                }
                .widgetParticleExclusion()
                sprite(metrics)
                    .padding(.horizontal, Self.tallSpriteInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                tankProgress(metrics, style: .compact)
                    .widgetParticleExclusion()
            }
            .foregroundStyle(.white)
        } else {
            emptySystem(symbolFont: .system(size: 56), textFont: .title3)
        }
    }

    /// Between the readout's foot and the waterline: the tank's 26 pt.
    private static let skyReadoutBottomGap: CGFloat = 26

    /// Room either side of the creature on the large and extra-large portrait tiles, inside
    /// the content margin. A fish is about three times as long as it is tall, so on these
    /// tiles it is held by their width, and without this it ran almost to the tile's edges.
    private static let tallSpriteInset: CGFloat = 28

    /// The sky the tile draws, or `nil` for none: weather off, a finished tank, River
    /// Storm, or a family that does not fetch it. `.some(nil)` is the neutral sky of
    /// a weather reading that could not be had, which keeps its place so nothing
    /// under it moves.
    private var skyState: TankForecast?? {
        guard entry.snapshot.tank != nil else { return nil }
        switch entry.weather {
        case let .current(weather): return .some(weather.forecast(at: entry.date))
        case .unavailable: return .some(nil)
        case .hidden: return nil
        }
    }

    /// The tank's sky over the top of the water, with the light it lets in below
    /// the surface: sun rays on a clear or partly cloudy day, the moonbeam at night,
    /// and at night the cool wash the tank lays over its water. Still: a widget is
    /// one frame, so nothing moves and no lightning strikes.
    @ViewBuilder
    private func skyBackground(_ forecast: TankForecast?) -> some View {
        let skyMetrics = WeatherSkyMetrics.standard
        let night = forecast?.daylight(at: entry.date) == .night
        ZStack(alignment: .top) {
            Group {
                if night {
                    LinearGradient(
                        colors: [
                            Color("Weather.Sky.NightTop", bundle: .sharedUI).opacity(0.18),
                            Color("Weather.Sky.NightTop", bundle: .sharedUI).opacity(0.32),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                if let forecast, forecast.condition == .clear || forecast.condition == .partlyCloudy {
                    if night {
                        WeatherMoonbeam(isPartlyCloudy: forecast.condition == .partlyCloudy)
                    } else {
                        WeatherSunRays()
                    }
                }
            }
            .padding(.top, skyMetrics.waterTop)
            WeatherSkyBand(forecast: forecast, reduceMotion: true, isActive: false)
                .frame(height: skyMetrics.bandHeight)
        }
        .environment(\.weatherSkyMetrics, skyMetrics)
    }

    /// The readout in the sky's corner: the tank's own sizes, its ink chosen by how
    /// bright the sky is, as the tank chooses it. "Weather unavailable" over the
    /// neutral sky, with no mark, since no Apple data is shown.
    @ViewBuilder
    private func skyReadout(_ forecast: TankForecast?) -> some View {
        let ink = Color("Weather.Sky.Ink", bundle: .sharedUI)
        if let forecast, case let .current(weather) = entry.weather {
            let bright = forecast.skyIsBright(at: entry.date)
            VStack(alignment: .trailing, spacing: 2) {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(weather.temperature, format: .measurement(
                        width: .narrow, usage: .weather, hidesScaleName: true,
                        numberFormatStyle: .number.precision(.fractionLength(0))
                    ))
                    .font(.system(size: 34, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    Text(verbatim: weather.condition)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .combine)
                if let mark = UIImage(data: bright ? weather.attributionMarkLight : weather.attributionMark) {
                    // Apple's variants name the ground, not the ink.
                    Link(destination: weather.attributionURL) {
                        Image(uiImage: mark)
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 62, height: 12)
                    }
                    .accessibilityLabel(Text(verbatim: "Apple Weather"))
                }
            }
            .foregroundStyle(bright ? ink : .white)
        } else {
            Text("Tank.Weather.Unavailable", bundle: .sharedUI)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(ink)
        }
    }

    /// Takes its type sizes as parameters so the extra-large canvas doesn't
    /// render a `largeTitle` fish adrift in 750pt of width. The defaults are
    /// what small/medium/large draw.
    ///
    /// White, as every other system tile draws: the empty tile sits on Still
    /// Water's dark stops rather than the system background, where the adaptive
    /// `.secondary` it used to take would be dark grey on dark water in Light
    /// mode.
    private func emptySystem(
        symbolFont: Font = .largeTitle,
        textFont: Font = .callout
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "fish")
                .font(symbolFont)
            Text("Widget.Empty", bundle: .module)
                .font(textFont)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .widgetParticleExclusion()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Accessory families (lock screen)

    /// Today's walk while the tank has one to draw, a check once the goal is met,
    /// and the tank's steps otherwise - an empty ring with no tank at all.
    private var circular: some View {
        TankAccessory.Ring(walk: metrics?.walk, tankFraction: metrics?.stepsFraction ?? 0)
    }

    /// The name and the day, the tank's bar, and today's walk under it.
    @ViewBuilder
    private var rectangular: some View {
        if let metrics {
            TankAccessory.Rectangular(
                name: metrics.nameText,
                day: Text("Widget.Day \(metrics.dayNumber)", bundle: .module),
                tankFraction: metrics.stepsFraction,
                walk: metrics.walk
            )
        } else {
            emptyLabel
        }
    }

    /// Today's count against the goal, or how far the tank has been walked
    /// without a walk to draw.
    @ViewBuilder
    private var inline: some View {
        if let metrics {
            TankAccessory.Inline(tankFraction: metrics.stepsFraction, walk: metrics.walk)
        } else {
            emptyLabel
        }
    }

    private var emptyLabel: some View {
        Label {
            Text("Widget.Empty", bundle: .module)
        } icon: {
            Image(systemName: "fish")
        }
    }

    // MARK: - Building blocks

    /// The creature at its current growth stage, or the species' SF Symbol
    /// fallback when that stage's imageset hasn't shipped.
    ///
    /// Three sources, in order. `entry.sprite` is the App Group cache the host
    /// app fills, and the only one the shipping extension can use: this target
    /// does not link `CreatureArt`, because Xcode copies an SPM resource bundle
    /// into every product that links its target and doing so here would put a
    /// second ~93 MB copy of the catalog inside the app.
    ///
    /// The catalog branch is not dead code, and it is never taken in the
    /// extension: `TankWidgetShowcase` mounts this same view *inside the app*,
    /// for onboarding's home-screen page, the widgets at the top of Settings,
    /// the widget how-to's pictures and the App Store deck's `06_Glance`
    /// frame, where the catalog is present. Without it each would render an SF
    /// Symbol.
    @ViewBuilder
    private func sprite(_ metrics: Metrics) -> some View {
        if let cached = entry.sprite {
            fittedSprite(cached)
        } else if let art = metrics.species.uiImage(.stage(metrics.stage), variant: metrics.variantID) {
            fittedSprite(art)
        } else if let symbol = UIImage(systemName: metrics.species.symbolPlaceholder) {
            fittedSprite(symbol.withTintColor(.white, renderingMode: .alwaysOriginal))
                .padding(8)
        }
    }

    private func fittedSprite(_ image: UIImage) -> some View {
        let silhouette = image.cgImage.map { ImageSilhouette.unitRects(in: $0) }
            ?? [CGRect(x: 0, y: 0, width: 1, height: 1)]
        return GeometryReader { proxy in
            let scale = min(
                proxy.size.width / max(1, image.size.width),
                proxy.size.height / max(1, image.size.height)
            )
            Image(uiImage: image)
                .resizable()
                // Explicit fitted dimensions keep the anchor off the flexible
                // slot. Only visible parts of the art reserve particle space.
                .frame(width: image.size.width * scale, height: image.size.height * scale)
                .widgetParticleExclusion(clearance: 12, unitRects: silhouette)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }

    /// "Day N · {localized stage name}" — leads with the real progress signal
    /// (the creature's stage), or a completion line once the tank is done.
    @ViewBuilder
    private func caption(_ metrics: Metrics) -> some View {
        if metrics.isCompleted {
            Text("Widget.Complete", bundle: .module)
        } else {
            // The stage name is interpolated as a `Text`, not a resolved
            // `String`. A `String` has to be looked up before the outer format
            // is localized, and `String(localized:)` reads the process language
            // rather than the environment locale — so the caption would
            // localize while the stage name inside it stayed in English.
            // Interpolating a `Text` defers that lookup, and the key it
            // resolves comes from a `String` variable, which is what selects
            // `LocalizedStringKey.init(_ value: String)` over the
            // interpolation overload that would look up "GrowthStage.%@".
            // The extracted key is unchanged ("Widget.Day.Stage %lld %@").
            Text(
                "Widget.Day.Stage \(metrics.dayNumber) \(Text(LocalizedStringKey(metrics.stage.nameKey), bundle: .sharedUI))",
                bundle: .module
            )
        }
    }

    /// The creature name, wrapped rather than truncated.
    ///
    /// The name is the one string here with no length ceiling - it is user
    /// data, and the default is the localized species name, which is already
    /// long enough to ellipse on the *widest* canvas the widget ships
    /// ("Blacktip reef sh…" on extra-large). A truncated name is the worst
    /// failure available to this surface, because the name is what the glance
    /// is about, so it takes a second line; the scale factor only engages when
    /// two lines still don't fit, which is where the small family lands on the
    /// longest names.
    private static let nameLineLimit = 2
    private static let nameMinimumScale = 0.7

    private func nameLabel(
        _ metrics: Metrics,
        font: Font,
        alignment: TextAlignment = .leading
    ) -> some View {
        metrics.nameText
            .font(font)
            .lineLimit(Self.nameLineLimit)
            .minimumScaleFactor(Self.nameMinimumScale)
            .multilineTextAlignment(alignment)
    }

    /// Bar sizing per family. `compact` is what small/medium/large draw;
    /// `expanded` is for the extra-large canvas, where a 5pt capsule spanning
    /// ~350pt reads as a hairline rather than a progress bar.
    ///
    /// Today's walk under the bar takes its sizes from here too, so it scales with
    /// the bar it sits under: its ring in the bar's icon column, a little narrower
    /// than the column, today's count set semibold, and the time left a size down
    /// from the count.
    struct BarStyle {
        let barHeight: CGFloat
        let iconWidth: CGFloat
        let font: Font
        let spacing: CGFloat
        let ringDiameter: CGFloat
        /// Today's count, set semibold.
        let walkFont: Font
        /// The time left, or "Goal met" set semibold.
        let walkStatusFont: Font
        /// Between the tank's bar and today's walk under it.
        let walkRowSpacing: CGFloat

        static let compact = BarStyle(
            barHeight: 5, iconWidth: 16, font: .caption2, spacing: 6,
            ringDiameter: 14, walkFont: .caption, walkStatusFont: .caption2, walkRowSpacing: 6
        )
        static let expanded = BarStyle(
            barHeight: 10, iconWidth: 26, font: .body, spacing: 12,
            ringDiameter: 22, walkFont: .body, walkStatusFont: .subheadline, walkRowSpacing: 10
        )
    }

    /// The tank's bar, and under it today's walk while the tank has one to draw,
    /// on the families with room for words: a bar for the tank and a ring for
    /// today, as the tank screen draws them. With no walk it is the bar alone,
    /// exactly as the widget drew it before there was a walk.
    ///
    /// `showsWalkStatus` drops the time left, which the medium family does when a
    /// name on two lines leaves its column no room for the row's second line.
    @ViewBuilder
    private func tankProgress(_ metrics: Metrics, style: BarStyle, showsWalkStatus: Bool = true) -> some View {
        let bar = labelledBar(
            icon: "figure.walk",
            value: metrics.stepsFraction,
            trailing: metrics.stepsTrailing,
            tint: .green,
            style: style
        )
        if let walk = metrics.walk {
            VStack(alignment: .leading, spacing: style.walkRowSpacing) {
                bar
                walkRow(walk, style: style, showsStatus: showsWalkStatus)
            }
        } else {
            bar
        }
    }

    /// Today's walk: the ring in the bar's icon column, then "Today 2,900 / 4,800",
    /// then "about 20 min left" or "Goal met" - beside the count where the row is
    /// wide enough for both, under it where it is not.
    ///
    /// **The numbers in full**, as the tank draws them, not compact like the bar's
    /// "48K/60K": today's are four digits, and the bar's count is where the room ran
    /// out. Both lines scale down before they clip, a French count on a phone's
    /// medium tile being the case that needs it.
    ///
    /// One element to VoiceOver, which reads the whole of it whichever parts the
    /// canvas had room to draw.
    private func walkRow(_ walk: DailyWalk, style: BarStyle, showsStatus: Bool) -> some View {
        Group {
            if showsStatus {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: style.spacing) {
                        walkRing(walk, style: style)
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            walkCount(walk, style: style)
                            Spacer(minLength: Self.walkStatusGap)
                            walkStatus(walk, style: style)
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        walkCountLine(walk, style: style)
                        // Under the count, not under the ring.
                        walkStatus(walk, style: style)
                            .padding(.leading, style.iconWidth + style.spacing)
                    }
                }
            } else {
                walkCountLine(walk, style: style)
            }
        }
        .dailyWalkAccessibility(walk)
    }

    /// The least space between today's count and the time left beside it.
    private static let walkStatusGap: CGFloat = 12

    /// How far today's words may shrink before they clip. French sets the floor: its
    /// count is the longest ("Aujourd’hui 24 800 / 12 500" at a five-digit walk), and
    /// on the medium tile of the smallest iPhone iOS 26 runs on, the SE, it needs 0.7
    /// to fit beside the ring.
    private static let walkMinimumScale: CGFloat = 0.7

    /// The ring and today's count, the part of the row every family keeps.
    private func walkCountLine(_ walk: DailyWalk, style: BarStyle) -> some View {
        HStack(spacing: style.spacing) {
            walkRing(walk, style: style)
            walkCount(walk, style: style)
        }
    }

    /// Today's ring, as the tank draws it under its steps bar and the Progress tab
    /// on its Goals met card: filling in green, a check once the goal is met. It
    /// sits in the bar's icon column, under the walking figure. Its ground is dark
    /// water, since the widget's water is always its journey's dark palette, which
    /// gives it the same white track the bar has.
    private func walkRing(_ walk: DailyWalk, style: BarStyle) -> some View {
        DailyWalkRing(
            fraction: walk.fraction,
            isMet: walk.isMet,
            ground: .overWater(isBright: false),
            diameter: style.ringDiameter
        )
        .frame(width: style.iconWidth)
    }

    /// "Today 2,900 / 4,800": the one sentence for today's walk, which the tank
    /// says too (`DailyWalkWords`).
    private func walkCount(_ walk: DailyWalk, style: BarStyle) -> some View {
        DailyWalkWords.today(walk)
            .font(style.walkFont.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(Self.walkMinimumScale)
    }

    /// "about 20 min left", or "Goal met": the tank's own words
    /// (`DailyWalkStatusText`). A size down from today's count rather than a
    /// shade lighter, as the widget's other secondary lines are: the palest dark
    /// stop the water can draw leaves no contrast to spend on opacity.
    private func walkStatus(_ walk: DailyWalk, style: BarStyle) -> some View {
        DailyWalkStatusText(isMet: walk.isMet, minutesLeft: walk.minutesLeft)
            .font(walk.isMet ? style.walkStatusFont.weight(.semibold) : style.walkStatusFont)
            .lineLimit(1)
            .minimumScaleFactor(Self.walkMinimumScale)
    }

    /// Thin unlabelled progress capsule for the small family.
    private func miniBar(_ value: Double, tint: Color, height: CGFloat = BarStyle.compact.barHeight) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule()
                    .fill(tint)
                    .frame(width: max(4, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: height)
    }

    /// Icon + capsule + trailing count, for the medium/large/extra-large families.
    func labelledBar(
        icon: String,
        value: Double,
        trailing: String,
        tint: Color,
        style: BarStyle = .compact
    ) -> some View {
        HStack(spacing: style.spacing) {
            Image(systemName: icon)
                .font(style.font)
                .frame(width: style.iconWidth)
            miniBar(value, tint: tint, height: style.barHeight)
            // On one line at its own width, the bar beside it giving way. Offered its share of
            // the row, a long count wrapped inside a number: German's compact notation keeps
            // thousands whole, so a medium tile drew "53.600/60.0" over "00", and Spanish and
            // Portuguese broke "54 mil/60 mil" in two.
            Text(verbatim: trailing)
                .font(style.font.monospacedDigit())
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Derived metrics

    private struct Metrics {
        let species: Species
        let stage: GrowthStage
        /// A `Text`, not a `String`: an unnamed creature falls back to its
        /// species name, and resolving that eagerly reads the process language
        /// instead of the environment locale.
        let nameText: Text
        let dayNumber: Int
        let stepsFraction: Double
        let stepsTrailing: String
        let isCompleted: Bool
        let variantID: String?
        /// Today's walk, or `nil` for a family to draw exactly what it drew before
        /// there was one: a completed tank, and a running one whose phone has not
        /// read a walk (no step access, or a fresh install before its first read).
        let walk: DailyWalk?
    }

    private var metrics: Metrics? {
        guard let tank = entry.snapshot.tank else { return nil }
        // Credited: bounded to the tank's steps budget, for the fill.
        let stepDelta = ProgressionBudgets.creditedStepDelta(
            stepDelta: entry.snapshot.tankStepDelta,
            tankOrdinal: tank.tankOrdinal
        )
        // The stage the phone draws: the growth segment the tank's steps have
        // reached.
        let stage = tank.companionSpecies.growthStage(at: entry.snapshot.stageIndex)
        let stepsBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
        return Metrics(
            species: tank.companionSpecies,
            stage: stage,
            nameText: tank.companionName.isEmpty
                ? tank.companionSpecies.displayNameText
                : Text(verbatim: tank.companionName),
            dayNumber: entry.snapshot.dayNumber,
            // Continuous, not segment-quantized: the widget's bar is a plain
            // progress fill, so every walk should move it. The segment
            // crossings still drive the growth stage.
            stepsFraction: ProgressionBudgets.stepsFraction(
                stepDelta: stepDelta,
                tankOrdinal: tank.tankOrdinal
            ),
            // The tank's own rule for its label: the fill's count until the bar is full, then
            // every step actually walked, past the budget too ("200K/40K"), a completed tank's
            // stopping where it finished (`tankStepsWalked`).
            stepsTrailing: "\(StepsBarView.shownSteps(stepDelta: stepDelta, stepBudget: stepsBudget, actualSteps: entry.snapshot.tankStepsWalked).formatted(.number.notation(.compactName)))/\(stepsBudget.formatted(.number.notation(.compactName)))",
            isCompleted: tank.isCompleted,
            variantID: tank.variantID,
            walk: entry.snapshot.dailyWalk
        )
    }
}

/// Measure the full particle canvas so anchor resolution accounts for margins
/// and layout direction without reading an environment value.
private struct WidgetParticleBackground: View {
    let config: ParticleConfig
    let seed: UInt64
    let exclusions: [WidgetParticleExclusion]
    let insets: EdgeInsets

    var body: some View {
        GeometryReader { proxy in
            VisibleParticleField(
                config: config,
                seed: seed,
                exclusionRects: exclusions.flatMap { exclusion in
                    let frame = proxy[exclusion.bounds]
                    return exclusion.unitRects.map { unit in
                        CGRect(
                            x: frame.minX + unit.minX * frame.width,
                            y: frame.minY + unit.minY * frame.height,
                            width: unit.width * frame.width, height: unit.height * frame.height
                        ).insetBy(dx: -exclusion.clearance, dy: -exclusion.clearance)
                    }
                },
                minimumCount: GlanceWaterBackdrop.defaultMinimumMarks
            )
            // This reader runs again whenever the widget moves on screen, every frame of a
            // scroll in Settings; the field only redraws when what it draws has changed.
            .equatable()
        }
        // Expand the geometry reader itself, keeping its anchor coordinates
        // aligned with the particle canvas. Directional padding handles RTL.
        .padding(EdgeInsets(
            top: -insets.top, leading: -insets.leading,
            bottom: -insets.bottom, trailing: -insets.trailing
        ))
    }
}

private struct WidgetParticleExclusion {
    let bounds: Anchor<CGRect>
    let clearance: CGFloat
    let unitRects: [CGRect]
}

private struct WidgetParticleExclusionsKey: PreferenceKey {
    static var defaultValue: [WidgetParticleExclusion] { [] }

    static func reduce(value: inout [WidgetParticleExclusion], nextValue: () -> [WidgetParticleExclusion]) {
        value.append(contentsOf: nextValue())
    }
}

private extension View {
    /// Measure artwork before its flexible frame, and text after font and
    /// wrapping modifiers, so the protected area follows the actual layout.
    func widgetParticleExclusion(
        clearance: CGFloat = 6,
        unitRects: [CGRect] = [CGRect(x: 0, y: 0, width: 1, height: 1)]
    ) -> some View {
        anchorPreference(key: WidgetParticleExclusionsKey.self, value: .bounds) {
            [WidgetParticleExclusion(bounds: $0, clearance: clearance, unitRects: unitRects)]
        }
    }
}
