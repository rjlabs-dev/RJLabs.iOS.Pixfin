#if os(iOS)
import AppDependencies
import AppTesting
import Foundation
import Models
import SnapshotTesting
import SwiftUI
import Testing
import WidgetKit

@testable import Widgets

/// Snapshots of the home-screen tank widget, rendered on the iOS host with the
/// `widgetFamily` forced per family (the env value is read-only, so the view
/// exposes `content(for:)` / `background(for:)`). Each family is composed as
/// `background + content` to mirror what `containerBackground(for: .widget)`
/// draws at runtime: the tank's own water behind system families (Still Water
/// with no tank), clear behind accessory ones. The water is a still frame, so
/// its particles are in these baselines, unlike the live tank's. The system
/// monochrome tint isn't applied here, so accessory colours render full, which
/// is fine for layout coverage.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankWidgetSnapshotTests {

    /// The widget is the strongest case for language coverage in the app: its
    /// canvas is fixed, so a caption that runs longer than English clips or
    /// truncates rather than reflowing. The day + growth-stage caption is the
    /// specific risk — stage names localize to noticeably longer strings (e.g.
    /// `Leptocephalus` → `レプトケファルス`) inside the small family's width.
    ///
    /// Baselines land in `__Snapshots__/TankWidgetSnapshotTests/<language>/`, so
    /// the image name only has to describe the family / variant / theme.
    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func widget(variant: Variant, language: SnapshotLanguage) {
        // `@Test(arguments:)` takes at most two collections, so theme and family
        // loop inside. Japanese is captured in **one** theme: it's a text-fit
        // check, and fit doesn't depend on colour scheme — light/dark is already
        // covered in English. See `SnapshotLanguage.themes`.
        for theme in language.themes {
            for family in Family.allCases {
                assertWidget(
                    variant.snapshot,
                    family: family,
                    theme: theme,
                    language: language,
                    named: "\(family.rawValue)-\(variant.rawValue)-\(theme.label)"
                )
            }
        }
    }

    /// The creature name is the only string the widget draws with no length
    /// ceiling: it is user data, and its default is the localized species name,
    /// which is already long enough to ellipse on the *widest* canvas the widget
    /// ships - an unnamed blacktip reef shark rendered as "Blacktip reef sh…" on
    /// extra-large. The matrix above can't catch that: its fixture is named
    /// "Goldie", which fits everywhere.
    ///
    /// The fixture is the worst case rather than the reported one, because a
    /// fit test that renders the *second*-longest string can pass while the
    /// longest still clips. Across all nine catalogs that is the German peacock
    /// mantis shrimp, "Pfauen-Fangschreckenkrebs" - 25 characters, six more than
    /// the shark, and harder again because a German compound is one unbreakable
    /// word where the English name has two spaces to wrap at. Anything that
    /// survives this survives every other name in the catalog.
    ///
    /// One language and one theme, then: the language is picked by where the
    /// worst case lives rather than by coverage, and wrapping doesn't vary by
    /// colour scheme. The per-locale fit of ordinary-length copy is what the
    /// matrix's own language axis already covers.
    ///
    /// The Lock Screen's rectangular family gives the name one line, so there
    /// the day beside it gives way instead: at this 172 pt the name would need a
    /// little under its floor beside "Tag 1".
    @Test("the longest species name in any catalog wraps instead of truncating",
          arguments: Family.allCases)
    func longName(family: Family) {
        assertWidget(
            Self.snapshot(
                steps: 0,
                day: 1,
                completed: false,
                speciesID: "mantis-shrimp",
                name: "",
                // A five-digit goal with most of it still to walk, so the time left
                // runs past an hour ("noch etwa 1 Std., 55 Min."): the longest name
                // beside the longest time left, on every tile that draws today's walk.
                walk: Self.walk(steps: 1_200, goal: 12_500)
            ),
            family: family,
            theme: .light,
            language: .de,
            named: "\(family.rawValue)-longName-\(Theme.light.label)"
        )
    }

    /// A running tank whose phone has read no walk - no step access, or a fresh install
    /// before its first read - draws exactly what the widget drew before there was a
    /// walk: the tank's bar alone on the home screen, and on the Lock Screen the tank's
    /// ring, its bar under the name, and its percent. The matrix's running variants all
    /// carry a walk, so this is the one look at a tank without one: English and one
    /// theme, since the layout is the thing to see.
    @Test("a running tank with no walk draws the tank as it did before", arguments: Family.allCases)
    func noWalk(family: Family) {
        assertWidget(
            Self.snapshot(steps: 12_000, day: 1, completed: false),
            family: family,
            theme: .light,
            language: .en,
            named: "\(family.rawValue)-noWalk-\(Theme.light.label)"
        )
    }

    /// The rectangular family's day gives way before the creature's name does. On the
    /// iPhone SE's Lock Screen, 153 x 68 pt, the longest species name in any catalog,
    /// German's peacock mantis shrimp, would need about half its size beside "Tag 1",
    /// so the line is the name alone, whole, over the tank's bar and today's walk.
    /// The matrix's "Goldie" keeps the day everywhere.
    @Test("on the smallest Lock Screen the day gives way to the longest name")
    func rectangularGivesTheDayUpForTheName() {
        assertWidget(
            Self.snapshot(
                steps: 12_000,
                day: 1,
                completed: false,
                speciesID: "mantis-shrimp",
                name: "",
                walk: Self.walk(steps: 2_900, goal: 4_800)
            ),
            family: .rectangular,
            size: CGSize(width: 153, height: 68),
            theme: .light,
            language: .de,
            named: "rectangular-smallestLockScreen-\(Theme.light.label)"
        )
    }

    /// The inline line says today's walk in words where it has the room, and cuts the
    /// word before the numbers where it has not. The matrix renders it at 172 pt,
    /// narrower than any iPhone gives the family (225 to 257 pt), so there each
    /// language shows whichever of the two fits; this is the common iPhone's 234 pt,
    /// where English keeps "Today".
    @Test("the inline line keeps its word where it has the room")
    func inlineKeepsItsWordWhereItFits() {
        assertWidget(
            Variant.early.snapshot,
            family: .inline,
            size: CGSize(width: 234, height: 26),
            theme: .light,
            language: .en,
            named: "inline-roomy-\(Theme.light.label)"
        )
    }

    /// The medium column drops the time left before it would crowd the creature's
    /// name, the one string that must never truncate. It takes the smallest medium
    /// tile an iPhone that runs iOS 26 has, the SE's 321 x 148 pt, at the content
    /// margin WidgetKit adds, and an unnamed blacktip reef shark, whose English name
    /// takes two lines there: the column needs about 118 pt for the name, the caption,
    /// the bar and both lines of today's walk, and has 116. So the name keeps both of
    /// its lines and today's count keeps its ring.
    ///
    /// The matrix cannot show this: it renders at no margin on a taller tile, which
    /// always has room for the row's second line.
    @Test("on the smallest medium tile the time left goes before the name does")
    func mediumDropsTheTimeLeftFirst() {
        assertWidget(
            Self.snapshot(
                steps: 12_000,
                day: 1,
                completed: false,
                speciesID: "blacktip-reef-shark",
                name: "",
                walk: Self.walk(steps: 2_900, goal: 4_800)
            ),
            family: .medium,
            size: CGSize(width: 321, height: 148),
            contentMargin: TankWidgetShowcase.systemContentMargin,
            theme: .light,
            language: .en,
            named: "medium-smallestTile-\(Theme.light.label)"
        )
    }

    /// The extra-large portrait tile draws the tank's weather sky over its water
    /// whenever weather is on: each sky the tank draws (clear, cloud, rain, snow,
    /// fog, a storm) across day, dusk and night, so the readout's ink is seen on
    /// light and dark skies, and the neutral sky of a reading that could not be had.
    /// English and one theme: the widget's water is always the dark palette, and the
    /// sky does not follow the appearance either.
    @Test("the portrait tile draws the weather sky", arguments: SkyFixture.allCases)
    func portraitSky(sky: SkyFixture) {
        assertWidget(
            Variant.early.snapshot,
            weather: sky.weather,
            family: .extraLargePortrait,
            theme: .light,
            language: .en,
            named: "extraLargePortrait-\(sky.rawValue)-\(Theme.light.label)"
        )
    }

    enum SkyFixture: String, CaseIterable, Sendable {
        case clearDay, partlyCloudyDusk, cloudyDay, rainDay, snowNight, fogDay, thunderstorm, clearNight, unavailable

        var weather: TankWidgetWeatherState {
            switch self {
            case .clearDay:         return .current(Self.weather(.clear, .day))
            case .partlyCloudyDusk: return .current(Self.weather(.partlyCloudy, .dusk))
            case .cloudyDay:        return .current(Self.weather(.cloudy, .day))
            case .rainDay:          return .current(Self.weather(.rain, .day))
            case .snowNight:        return .current(Self.weather(.snow, .night))
            case .fogDay:           return .current(Self.weather(.fog, .day))
            case .thunderstorm:     return .current(Self.weather(.thunderstorm, .day))
            case .clearNight:       return .current(Self.weather(.clear, .night))
            case .unavailable:      return .unavailable
            }
        }

        /// Sun events placed around the entry's instant so it falls in `daylight`.
        /// No attribution marks: a test has none of Apple's images to draw.
        private static func weather(_ sky: SkyCondition, _ daylight: TankForecast.Daylight) -> TankWidgetWeather {
            let now = TankWidgetSnapshotTests.entryDate
            let (sunrise, sunset): (TimeInterval, TimeInterval) = switch daylight {
            case .day:   (-3 * 3600, 6 * 3600)
            case .dusk:  (-10 * 3600, 10 * 60)
            case .night: (3 * 3600, 12 * 3600)
            }
            return TankWidgetWeather(
                temperature: Measurement(value: 18, unit: .celsius),
                condition: sky.rawValue,
                symbolName: sky.symbol,
                expiresAt: now.addingTimeInterval(1800),
                attributionURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!,
                attributionMark: Data(),
                attributionMarkLight: Data(),
                sky: sky,
                isDaylight: daylight != .night,
                sunrise: now.addingTimeInterval(sunrise),
                sunset: now.addingTimeInterval(sunset)
            )
        }
    }

    /// Renders one family the way WidgetKit's container would - the background
    /// under the content - into the language's baseline directory. Source
    /// location is forwarded so a failure points at the calling test, and so the
    /// caller's `#function` keeps naming the baseline file.
    ///
    /// At the family's matrix size with no content margin unless told otherwise,
    /// which is what the committed baselines were recorded against.
    private func assertWidget(
        _ snapshot: WatchTankSnapshot,
        weather: TankWidgetWeatherState = .hidden,
        family: Family,
        size: CGSize? = nil,
        contentMargin: CGFloat = 0,
        theme: Theme,
        language: SnapshotLanguage,
        named name: String,
        fileID: StaticString = #fileID,
        file filePath: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        let traits = UITraitCollection(userInterfaceStyle: theme.uiStyle)
        let widget = TankWidgetView(entry: TankWidgetEntry(
            date: Self.entryDate, snapshot: snapshot, sprite: nil, weather: weather
        ))
        let view = ZStack {
            widget.widgetBackground(for: family.widgetFamily)
            widget.content(for: family.widgetFamily)
                .padding(contentMargin)
        }
        .snapshotLanguage(language)
        .preferredColorScheme(theme.colorScheme)
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = theme.uiStyle
        assertSnapshot(
            of: host,
            as: .image(
                on: ViewImageConfig(safeArea: .zero, size: size ?? family.size, traits: traits),
                traits: traits
            ),
            named: name,
            language: language,
            fileID: fileID,
            file: filePath,
            testName: testName,
            line: line,
            column: column
        )
    }

    /// The snapshot matrix is the only place that enumerates families besides
    /// the widget configuration itself, and nothing else ties the two together
    /// - a family can be given a layout in `TankWidgetView` and still never be
    /// offered, which is how `systemExtraLarge` stayed unavailable on iPad. This
    /// fails in both directions: an undeclared family, and a declared one with
    /// no baseline.
    @Test("every shipped family has a snapshot baseline")
    func familyCoverage() {
        #expect(Set(Family.allCases.map(\.widgetFamily)) == Set(TankWidget.supportedFamilies))
    }

    enum Family: String, CaseIterable, Sendable {
        case small, medium, large, extraLarge, extraLargePortrait, circular, rectangular, inline

        var widgetFamily: WidgetFamily {
            switch self {
            case .small:       return .systemSmall
            case .medium:      return .systemMedium
            case .large:       return .systemLarge
            case .extraLarge:  return .systemExtraLarge
            case .extraLargePortrait:
                // iOS 27 only; the suite runs on an iOS 27 simulator.
                if #available(iOS 27.0, *) { return .systemExtraLargePortrait }
                return .systemLarge
            case .circular:    return .accessoryCircular
            case .rectangular: return .accessoryRectangular
            case .inline:      return .accessoryInline
            }
        }

        /// iPhone widget sizes, except `extraLarge` - that family exists only on
        /// iPad, so it takes the 13" iPad's own dimensions. It is the widest
        /// canvas the widget ships and therefore where a long localized name or
        /// stage caption is *least* likely to clip, but the check is worth
        /// having on the one family whose layout has no smaller sibling.
        var size: CGSize {
            switch self {
            case .small:       return CGSize(width: 158, height: 158)
            case .medium:      return CGSize(width: 338, height: 158)
            case .large:       return CGSize(width: 354, height: 382)
            case .extraLarge:  return CGSize(width: 752, height: 364)
            // The large tile's width at visionOS's portrait proportions (338 x 450),
            // which is all WidgetKit's documentation gives for the family: Apple
            // publishes no iPhone size for it yet. Re-measure on a device.
            case .extraLargePortrait: return CGSize(width: 354, height: 472)
            case .circular:    return CGSize(width: 76, height: 76)
            case .rectangular: return CGSize(width: 172, height: 76)
            case .inline:      return CGSize(width: 172, height: 26)
            }
        }
    }

    /// The running variants carry today's walk, one partway to its goal and one met,
    /// so every family shows both of its states in every language without a variant of
    /// its own: the home screen's row under the bar, and the Lock Screen's ring, third
    /// line and inline count. The completed tank carries none, as
    /// `WatchTankSnapshot.make` would leave it.
    enum Variant: String, CaseIterable, Sendable {
        case empty, early, midGrowth, completed

        var snapshot: WatchTankSnapshot {
            switch self {
            case .empty:
                return .empty
            case .early:
                // "Today 2,900 / 4,800", about 20 minutes left.
                return TankWidgetSnapshotTests.snapshot(
                    steps: 12_000,
                    day: 1,
                    completed: false,
                    walk: TankWidgetSnapshotTests.walk(steps: 2_900, goal: 4_800)
                )
            case .midGrowth:
                // Met: the ring is a check, and the time left reads "Goal met".
                return TankWidgetSnapshotTests.snapshot(
                    steps: 28_000,
                    day: 3,
                    completed: false,
                    walk: TankWidgetSnapshotTests.walk(steps: 6_200, goal: 5_500)
                )
            case .completed:
                return TankWidgetSnapshotTests.snapshot(steps: 40_000, day: 5, completed: true)
            }
        }
    }
}

// MARK: - Fixtures

extension TankWidgetSnapshotTests {

    /// The instant every entry is drawn for.
    nonisolated static let entryDate = Date(timeIntervalSince1970: 1000)

    nonisolated static func entry(_ snapshot: WatchTankSnapshot) -> TankWidgetEntry {
        TankWidgetEntry(date: entryDate, snapshot: snapshot)
    }

    /// Today's walk on the entry's own day, as the provider would have carried it there.
    nonisolated static func walk(steps: Int, goal: Int) -> DailyWalk {
        DailyWalk(day: DayKey(entryDate), steps: steps, goal: goal)
    }

    /// A tank #1 at a given lifetime step total, built directly so the derived
    /// bar and stage are deterministic. Defaults to a goldfish (5-stage → 4
    /// growth segments / 5 journey segments) named "Goldie", with no walk read.
    ///
    /// On its species' own default journey, so every fixture sits in the water
    /// it would really have: the reef creatures on the reef's, not Freshwater's.
    ///
    /// An empty `name` is not a degenerate fixture - it is the state a tank is
    /// actually in until the user renames the creature, and the view falls back
    /// to the localized species name there.
    nonisolated static func snapshot(
        steps: Int,
        day: Int,
        completed: Bool,
        speciesID: String = "goldfish",
        name: String = "Goldie",
        walk: DailyWalk? = nil
    ) -> WatchTankSnapshot {
        let species = BundledSpeciesRepository().species(id: speciesID)!
        let journey = BundledJourneyRepository().defaultJourney(for: species.theme)
        let tank = Tank(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: name,
            completedAt: completed ? Date(timeIntervalSince1970: 500) : nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: steps,
            dailyWalk: walk,
            dayNumber: day,
            creaturesRaised: completed ? 1 : 0,
            daysActive: day,
            generatedAt: entryDate
        )
    }
}
#endif
