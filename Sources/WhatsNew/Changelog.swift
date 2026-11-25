/// What one changelog line is: a new capability, an existing thing made
/// better, or something put right.
///
/// Modelled rather than left to the copy because it drives the row's icon and
/// tint, and a reader scanning for "what can I do now" needs to be able to
/// skip past the fixes without reading them.
public enum ChangelogEntryKind: String, Hashable, Sendable, CaseIterable {
    case feature
    case improvement
    case fix
}

/// One line in a release.
///
/// `id` is a kebab-case slug, globally unique across releases and **frozen
/// once shipped**, because it is what the copy is keyed on:
/// `Changelog.<id>.Title` and `Changelog.<id>.Description`. That is the same
/// id-as-key-segment convention `Species.<id>.Name` uses, and it carries the
/// same hazard - a `Text(LocalizedStringKey(...))` for a key that does not
/// exist draws the raw key on screen rather than failing - so treat a shipped
/// slug the way a shipped species id is treated and never rename one.
public struct ChangelogEntry: Hashable, Sendable, Identifiable {

    public let id: String
    public let kind: ChangelogEntryKind

    /// Whether a picture of this change is drawn under the row.
    ///
    /// For the changes a sentence undersells - a colour morph is a *colour*,
    /// and no wording of "five real bred varieties" does what showing them
    /// does. A release can illustrate as many entries as it needs.
    public let isIllustrated: Bool

    /// The SF Symbol of a Settings switch this entry asks the reader to turn on,
    /// or `nil` for the entries that ask nothing of them.
    ///
    /// Set, the row draws a picture of that switch, in the reader's language, so
    /// they know what to look for. Drawn rather than a screenshot because the
    /// title has to translate, which is the one thing an image cannot do.
    public let settingsSwitchIcon: String?

    public init(
        id: String,
        kind: ChangelogEntryKind,
        isIllustrated: Bool = false,
        settingsSwitchIcon: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.isIllustrated = isIllustrated
        self.settingsSwitchIcon = settingsSwitchIcon
    }

    /// Localization key for the short title line.
    public var titleKey: String { "Changelog.\(id).Title" }
    /// Localization key for the one-sentence explanation under it.
    public var descriptionKey: String { "Changelog.\(id).Description" }
    /// Localization key for the title of the Settings switch, when there is one.
    /// Holds the same words as that row's own title in Settings: this target
    /// cannot read that catalog, since `Settings` depends on this target.
    public var settingsSwitchTitleKey: String { "Changelog.\(id).SettingsSwitch" }

    /// Asset name of the illustration, in this target's own catalog.
    ///
    /// Derived from the slug rather than passed in, on the same rule as the
    /// two keys above: the id is the one thing an entry is spelled with, so an
    /// asset name and a slug cannot drift apart. It carries the same hazard as
    /// the keys, too, and a quieter one - a missing localization draws its raw
    /// key on screen, whereas a missing *image* draws nothing at all and the
    /// row simply looks like every other row. `ChangelogCatalogTests` is what
    /// turns that into a failing run.
    public var illustrationAssetName: String { "changelog-\(id)" }
}

/// One shipped version and everything worth telling the user about it.
public struct ChangelogRelease: Hashable, Sendable, Identifiable {

    /// The marketing version, exactly as it appears in `Shared.xcconfig` and on
    /// the App Store - so a user comparing this screen to Settings' Version row
    /// sees the same string. Never localized, never zero-padded.
    ///
    /// **There is deliberately no release date.** The only date available here
    /// is the tag date, which is not the day the build cleared review and is
    /// certainly not the day a given user received it - so it would present an
    /// approximation as a fact. Worse, the roadmap plans two- to four-month
    /// gaps between feature releases, which makes a months-old date at the top
    /// of the screen the *designed* steady state rather than a warning sign;
    /// the one thing a date buys (a liveness signal) inverts exactly when it
    /// would matter. The version alone locates the reader against Settings'
    /// Version row, which is the job nothing else on the screen can do.
    public let version: String
    public let entries: [ChangelogEntry]

    public var id: String { version }

    public init(version: String, entries: [ChangelogEntry]) {
        self.version = version
        self.entries = entries
    }

    /// Whether this release is newer than the last one the reader was shown,
    /// and so should be marked.
    ///
    /// An empty `lastSeenVersion` means *never recorded* and answers `false`
    /// for every release - see `SharedKeys.lastSeenChangelogVersion` for why
    /// that direction is the safe one.
    public func isUnseen(since lastSeenVersion: String) -> Bool {
        guard !lastSeenVersion.isEmpty else { return false }
        return Changelog.version(lastSeenVersion, precedes: version)
    }
}

// MARK: - The bundled catalog

public enum Changelog {

    /// Every release worth reading about, newest first.
    ///
    /// **Versions with nothing user-facing are deliberately absent** - 2.1.2 and
    /// 2.1.3 both shipped, and both were analytics-only. A line reading "bug
    /// fixes and performance improvements" teaches the reader nothing and
    /// teaches them to stop reading the screen, which is the one failure this
    /// screen cannot afford. Skipping is reversible: add the release here with
    /// its entries and it appears.
    ///
    /// **Entries within a release are ordered by kind** - features, then
    /// improvements, then fixes - so the reader scanning for "what can I do
    /// now" finds it at the top of each card and can stop reading when the
    /// wrenches start.
    ///
    /// **Adding a release:** prepend it, give every entry a fresh slug, and add
    /// `Changelog.<slug>.Title` / `.Description` to this target's
    /// `Localizable.xcstrings` in all nine languages. An illustrated entry also
    /// needs a `changelog-<slug>` imageset in this target's `Assets.xcassets`.
    /// `ChangelogCatalogTests` fails on a missing string, a missing image, an
    /// out-of-order version and a duplicate slug, so a half-finished entry does
    /// not reach the screen.
    public static let releases: [ChangelogRelease] = [
        ChangelogRelease(
            version: "3.5.0",
            entries: [
                ChangelogEntry(id: "diving-buddy", kind: .feature, isIllustrated: true),
                ChangelogEntry(id: "memories", kind: .feature, isIllustrated: true),
                ChangelogEntry(id: "pixfin-voice", kind: .feature, settingsSwitchIcon: "waveform"),
                ChangelogEntry(id: "creature-tap-details", kind: .improvement),
                ChangelogEntry(id: "completion-celebration", kind: .improvement),
                ChangelogEntry(id: "creature-sounds", kind: .improvement),
                ChangelogEntry(id: "steadier-weather", kind: .fix),
            ]
        ),
        ChangelogRelease(
            version: "3.4.0",
            entries: [
                ChangelogEntry(id: "giant-squid-ink", kind: .feature, isIllustrated: true),
                ChangelogEntry(id: "tap-tank-sky", kind: .improvement),
                ChangelogEntry(id: "widget-forecast-refresh", kind: .fix),
                ChangelogEntry(id: "continuous-bubble-haptics", kind: .fix),
            ]
        ),
        ChangelogRelease(
            version: "3.3.0",
            entries: [
                ChangelogEntry(id: "bubble-hold", kind: .feature),
                ChangelogEntry(id: "extra-large-widget", kind: .feature),
                ChangelogEntry(id: "large-widget-weather", kind: .improvement),
                ChangelogEntry(id: "health-settings-prompt", kind: .improvement),
            ]
        ),
        ChangelogRelease(
            version: "3.2.0",
            entries: [
                ChangelogEntry(
                    id: "tank-weather",
                    kind: .feature,
                    isIllustrated: true,
                    settingsSwitchIcon: "cloud.sun.fill"
                ),
                ChangelogEntry(id: "golden-shallows", kind: .feature, isIllustrated: true),
            ]
        ),
        ChangelogRelease(
            version: "3.1.0",
            entries: [
                ChangelogEntry(id: "iphone-duo", kind: .improvement),
            ]
        ),
        ChangelogRelease(
            version: "3.0.0",
            entries: [
                ChangelogEntry(id: "daily-walk", kind: .feature),
                ChangelogEntry(id: "progress-tab", kind: .feature),
                ChangelogEntry(id: "settings-widgets", kind: .feature),
                ChangelogEntry(id: "steps-only", kind: .improvement),
                ChangelogEntry(id: "walk-reminders", kind: .improvement),
                ChangelogEntry(id: "steps-bar-catch-up", kind: .improvement),
                ChangelogEntry(id: "redrawn-creatures", kind: .improvement),
                ChangelogEntry(id: "daily-walk-ring", kind: .improvement),
                ChangelogEntry(id: "glance-water", kind: .improvement),
                ChangelogEntry(id: "health-access-guide", kind: .improvement),
                ChangelogEntry(id: "regional-languages", kind: .improvement),
                ChangelogEntry(id: "feedback-attachment", kind: .improvement),
                ChangelogEntry(id: "freshwater-centered", kind: .fix),
            ]
        ),
        ChangelogRelease(
            version: "2.3.0",
            entries: [
                ChangelogEntry(id: "redeem-code", kind: .feature),
                ChangelogEntry(id: "completion-glide", kind: .fix),
            ]
        ),
        ChangelogRelease(
            version: "2.2.0",
            entries: [
                ChangelogEntry(id: "color-morph", kind: .feature, isIllustrated: true),
                ChangelogEntry(id: "morph-encyclopedia", kind: .feature),
                ChangelogEntry(id: "whats-new", kind: .feature),
                ChangelogEntry(id: "creature-name-button", kind: .improvement),
                ChangelogEntry(id: "reminders-pill", kind: .improvement),
                ChangelogEntry(id: "new-tank-flow", kind: .improvement),
                ChangelogEntry(id: "haptics", kind: .improvement),
                ChangelogEntry(id: "river-storm-weather", kind: .improvement),
                ChangelogEntry(id: "settings-website", kind: .improvement),
                ChangelogEntry(id: "health-access-refresh", kind: .fix),
                ChangelogEntry(id: "completion-audio", kind: .fix),
                ChangelogEntry(id: "creature-centered", kind: .fix),
                ChangelogEntry(id: "picker-scroll-jump", kind: .fix),
            ]
        ),
        ChangelogRelease(
            version: "2.1.1",
            entries: [
                ChangelogEntry(id: "onboarding-health-dead-end", kind: .fix),
            ]
        ),
        ChangelogRelease(
            version: "2.1.0",
            entries: [
                ChangelogEntry(id: "steps-access-notice", kind: .improvement),
                ChangelogEntry(id: "bars-bounded", kind: .fix),
                ChangelogEntry(id: "restore-cancel", kind: .fix),
            ]
        ),
        ChangelogRelease(
            version: "2.0.1",
            entries: [
                ChangelogEntry(id: "gallery-roster-always", kind: .improvement),
            ]
        ),
        ChangelogRelease(
            version: "2.0.0",
            entries: [
                ChangelogEntry(id: "satoyama-amazon", kind: .feature),
                ChangelogEntry(id: "every-species-illustrated", kind: .feature),
                ChangelogEntry(id: "gallery-collection", kind: .feature),
                ChangelogEntry(id: "nine-languages", kind: .feature),
                ChangelogEntry(id: "journey-audio", kind: .feature),
                ChangelogEntry(id: "share-cards", kind: .improvement),
            ]
        ),
        ChangelogRelease(
            version: "1.0.0",
            entries: [
                ChangelogEntry(id: "first-release", kind: .feature),
            ]
        ),
    ]

    /// The version a reader who has just been shown the whole screen has seen
    /// up to. Empty only if the catalog is, which no shipped build allows.
    public static var latestVersion: String { releases.first?.version ?? "" }

    /// Whether anything in the catalog is newer than `lastSeenVersion` - what
    /// the Settings row badges on.
    public static func hasUnseen(since lastSeenVersion: String) -> Bool {
        releases.contains { $0.isUnseen(since: lastSeenVersion) }
    }

    /// Whether the catalog has advanced by a **major or minor** release since
    /// `lastSeenVersion` - what the auto-presented sheet fires on.
    ///
    /// Deliberately a stricter rule than `hasUnseen`, and the pair is the whole
    /// design: a hotfix earns the quiet badge, not an interruption. Somebody who
    /// updates to 2.2.1 for a crash fix did not ask to be handed a changelog on
    /// launch; somebody who updates to 2.3.0 has new things to find.
    ///
    /// Compared against the newest release rather than scanned across all of
    /// them, which is equivalent because versions only ever go up: if any unseen
    /// release advanced the feature version, the newest one has.
    ///
    /// Suppression does **not** record the version - see `isFeatureRelease`.
    public static func hasUnseenFeatureRelease(since lastSeenVersion: String) -> Bool {
        isFeatureRelease(latestVersion, comparedTo: lastSeenVersion)
    }

    /// Whether `version` is a major or minor step above `lastSeenVersion`.
    ///
    /// Split out from `hasUnseenFeatureRelease` so the rule can be tested
    /// against versions the shipped catalog does not happen to contain - it
    /// currently holds no two releases that differ only in their patch number,
    /// so the case this rule exists for is otherwise unreachable.
    ///
    /// An empty `lastSeenVersion` answers `false`, exactly as `isUnseen` does:
    /// a fresh install has missed nothing, and the last thing it should meet is
    /// a changelog sheet over its first tank.
    static func isFeatureRelease(_ version: String, comparedTo lastSeenVersion: String) -> Bool {
        guard !lastSeenVersion.isEmpty else { return false }
        return featureComponents(lastSeenVersion).lexicographicallyPrecedes(featureComponents(version))
    }

    /// `major.minor`, dropping the patch. A two-element prefix rather than a
    /// zeroed third component, so "2.2" and "2.2.0" cannot disagree.
    private static func featureComponents(_ version: String) -> [Int] {
        Array(components(version).prefix(2))
    }

    /// Marketing-version ordering, compared component-wise.
    ///
    /// Not a string comparison: "2.10.0" sorts *before* "2.9.0" lexically and
    /// after it as a version, so the first double-digit minor would silently
    /// stop badging. Non-numeric junk drops out rather than trapping, which
    /// makes a malformed literal compare as a shorter version rather than
    /// crashing a screen; `ChangelogCatalogTests` is what catches it instead.
    static func version(_ lhs: String, precedes rhs: String) -> Bool {
        components(lhs).lexicographicallyPrecedes(components(rhs))
    }

    private static func components(_ version: String) -> [Int] {
        version.split(separator: ".").compactMap { Int($0) }
    }
}
