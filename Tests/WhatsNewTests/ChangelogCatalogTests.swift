import Foundation
import Testing
#if os(iOS)
import UIKit
#endif

@testable import WhatsNew

/// The changelog is a hand-maintained catalog rendered by id, so the two ways
/// it can rot are both silent on screen rather than loud at build time: an
/// entry whose copy was never written draws the raw key
/// ("Changelog.river-storm-weather.Title"), and an entry translated into eight
/// of the nine languages draws English inside an otherwise Japanese screen.
/// These tests are what turns both into a failing run.
struct ChangelogCatalogTests {

    /// The nine languages Pixfin ships. Held here rather than derived from the
    /// bundle so that a *dropped* localization fails too - deriving the
    /// expectation from the thing under test would make that case pass.
    private static let shippedLocalizations = [
        "en", "de", "es", "fr", "it", "pt", "ja", "zh-Hans", "zh-Hant",
    ]

    /// Every string the screen renders, chrome included.
    private static var allKeys: [String] {
        let chrome = [
            "WhatsNew.Title",
            "WhatsNew.Intro",
        ] + ChangelogEntryKind.allCases.map(\.accessibilityPrefixKey)
        let entries = Changelog.releases
            .flatMap(\.entries)
            .flatMap { entry in
                [entry.titleKey, entry.descriptionKey]
                    + (entry.settingsSwitchIcon == nil ? [] : [entry.settingsSwitchTitleKey])
            }
        return chrome + entries
    }

    // MARK: Copy

    /// Presence is probed with two different sentinel defaults, the way
    /// `SpeciesDisplayNameTests` does it: `localizedString(forKey:value:table:)`
    /// hands back `value` for a missing key, so two lookups with different
    /// sentinels agree only when a real string answered both. Comparing against
    /// a guessed fallback instead would pass by accident whenever the guess
    /// happened to match the copy.
    private func resolves(_ key: String, in bundle: Bundle) -> Bool {
        let a = bundle.localizedString(forKey: key, value: "\u{1}sentinel-a", table: nil)
        let b = bundle.localizedString(forKey: key, value: "\u{1}sentinel-b", table: nil)
        return a == b
    }

    private func bundle(forLocalization localization: String) -> Bundle? {
        Bundle.module
            .path(forResource: localization, ofType: "lproj")
            .flatMap(Bundle.init(path:))
    }

    @Test("every changelog string resolves in every shipped language")
    func everyStringIsTranslated() throws {
        for localization in Self.shippedLocalizations {
            let localized = try #require(
                bundle(forLocalization: localization),
                """
                No \(localization).lproj in WhatsNew's resource bundle. Either \
                the localization was dropped from the catalog, or it never had \
                a single translated string to compile.
                """
            )
            for key in Self.allKeys {
                #expect(
                    resolves(key, in: localized),
                    """
                    \(localization): no "\(key)" in \
                    Sources/WhatsNew/Resources/Localizable.xcstrings. A changelog \
                    row renders its key through `Text(LocalizedStringKey(...))`, \
                    which draws the raw key rather than failing.
                    """
                )
            }
        }
    }

    /// The sentinel probe has to be able to fail, or the test above is a no-op
    /// that would keep passing after a refactor broke the lookup.
    @Test("the sentinel probe reports a genuinely absent key as missing")
    func probeDetectsAMissingKey() throws {
        let english = try #require(bundle(forLocalization: "en"))
        #expect(!resolves("Changelog.not-an-entry.Title", in: english))
    }

    // MARK: Catalog shape

    @Test("entry slugs are unique across every release")
    func slugsAreUnique() {
        let slugs = Changelog.releases.flatMap(\.entries).map(\.id)
        #expect(
            Set(slugs).count == slugs.count,
            "Duplicate slug: two entries would share one localization key and one SwiftUI identity."
        )
    }

    @Test("versions are unique and listed newest first")
    func releasesAreOrdered() {
        let versions = Changelog.releases.map(\.version)
        #expect(!versions.isEmpty)
        #expect(Set(versions).count == versions.count, "Duplicate version: \(versions)")

        // The screen renders the catalog in array order and there is no date to
        // sort by, so the ordering has to be checked against the one thing that
        // is on screen. Compared component-wise rather than as strings, because
        // "2.10.0" sorts before "2.9.0" lexically and after it as a version.
        for (newer, older) in zip(versions, versions.dropFirst()) {
            #expect(
                Self.components(older).lexicographicallyPrecedes(Self.components(newer)),
                "Listed newest-first, so \(newer) must sort above \(older): \(versions)"
            )
        }
    }

    private static func components(_ version: String) -> [Int] {
        version.split(separator: ".").compactMap { Int($0) }
    }

    /// A release carrying no entries would draw an empty card under a version
    /// header. The catalog's rule is to omit such a version outright - 2.1.2
    /// and 2.1.3 both shipped and neither is listed - so an empty one means
    /// somebody added the release and not the copy.
    @Test("no release is listed with an empty entry list")
    func everyReleaseHasEntries() {
        for release in Changelog.releases {
            #expect(!release.entries.isEmpty, "\(release.version) has no entries")
        }
    }

    // MARK: Illustrations

    /// At most one picture per release, which the type's own doc states and
    /// nothing else holds to. The point of an illustration is that the eye
    /// lands on it, and two of them on one card cancel each other out.
    @Test("no release carries more than one illustration")
    func atMostOneIllustrationPerRelease() {
        for release in Changelog.releases {
            let count = release.entries.filter(\.isIllustrated).count
            #expect(count <= 1, "\(release.version) carries \(count) illustrations")
        }
    }

#if os(iOS)
    /// A missing image is the quietest failure this screen has. A missing
    /// localization at least draws its raw key, which somebody eventually
    /// notices; an absent imageset draws *nothing*, and the row just looks
    /// like every other row. So this is the only thing that reports it.
    ///
    /// `Bundle.module` here is `WhatsNew`'s, not the test target's - this
    /// target declares no resources of its own, so SPM generates no accessor
    /// for it and `@testable import` supplies the one under test. The
    /// localization probe above already leans on that.
    @Test("every illustrated entry resolves its image")
    func illustrationsResolve() {
        for entry in Changelog.releases.flatMap(\.entries) where entry.isIllustrated {
            #expect(
                UIImage(named: entry.illustrationAssetName, in: Bundle.module, compatibleWith: nil) != nil,
                """
                No "\(entry.illustrationAssetName)" imageset in \
                Sources/WhatsNew/Resources/Assets.xcassets. An illustrated row \
                whose image is absent draws nothing at all.
                """
            )
        }
    }

    /// The image probe has to be able to fail, for the same reason the
    /// sentinel probe above does: otherwise the test is a no-op that would
    /// keep passing after a refactor broke the lookup.
    @Test("the image probe reports a genuinely absent asset as missing")
    func imageProbeDetectsAMissingAsset() {
        #expect(UIImage(named: "changelog-not-an-entry", in: Bundle.module, compatibleWith: nil) == nil)
    }
#endif

    // MARK: Unseen rules

    /// The trap this comparison exists for: "2.10.0" sorts *before* "2.9.0" as
    /// a string and after it as a version, so a lexical compare would silently
    /// stop badging on the first double-digit minor.
    @Test("versions compare component-wise, not lexically")
    func versionsCompareNumerically() {
        #expect(Changelog.version("2.9.0", precedes: "2.10.0"))
        #expect(!Changelog.version("2.10.0", precedes: "2.9.0"))
        #expect(Changelog.version("2.9.0", precedes: "10.0.0"))
        #expect(!Changelog.version("2.2.0", precedes: "2.2.0"), "Equal versions: neither precedes")
    }

    /// An unrecorded value means a fresh install or a build predating the key.
    /// Neither has *missed* a release, and guessing the other way would badge
    /// every release at once, so it has to answer "nothing is new".
    @Test("an unrecorded last-seen version marks nothing")
    func emptyLastSeenMarksNothing() {
        for release in Changelog.releases {
            #expect(!release.isUnseen(since: ""), "\(release.version) marked against an empty record")
        }
        #expect(!Changelog.hasUnseen(since: ""))
    }

    @Test("a reader shown the newest release has nothing unseen")
    func latestLeavesNothingUnseen() {
        #expect(Changelog.latestVersion == Changelog.releases.first?.version)
        for release in Changelog.releases {
            #expect(!release.isUnseen(since: Changelog.latestVersion))
        }
        #expect(!Changelog.hasUnseen(since: Changelog.latestVersion))
    }

    /// The boundary is exclusive: the release you were last shown is not
    /// itself new, everything above it is.
    @Test("only releases above the recorded one are marked")
    func onlyNewerReleasesAreMarked() throws {
        let versions = Changelog.releases.map(\.version)
        let boundary = try #require(versions.dropFirst().first, "needs at least two releases")

        for release in Changelog.releases {
            let expected = Changelog.version(boundary, precedes: release.version)
            #expect(
                release.isUnseen(since: boundary) == expected,
                "\(release.version) marked wrongly against a boundary of \(boundary)"
            )
        }
        #expect(!Changelog.releases[1].isUnseen(since: boundary), "The boundary itself is not new")
        #expect(Changelog.releases[0].isUnseen(since: boundary))
        #expect(Changelog.hasUnseen(since: boundary))
    }

    /// Anything older than the whole catalog leaves every release unseen -
    /// the state of a reader who skipped several updates.
    @Test("a version below the catalog marks every release")
    func staleLastSeenMarksEverything() {
        for release in Changelog.releases {
            #expect(release.isUnseen(since: "0.0.1"), "\(release.version) not marked")
        }
        #expect(Changelog.hasUnseen(since: "0.0.1"))
    }

    // MARK: The auto-present rule

    /// The constraint this rule exists for: a hotfix earns the quiet badge, not
    /// an interruption. Asserted against synthetic versions because the shipped
    /// catalog holds no two releases differing only in their patch number, so
    /// the case is otherwise unreachable.
    @Test("a patch bump is not a feature release; a minor or major one is")
    func onlyMajorAndMinorCountAsFeatureReleases() {
        #expect(!Changelog.isFeatureRelease("2.2.1", comparedTo: "2.2.0"), "A hotfix must not interrupt")
        #expect(!Changelog.isFeatureRelease("2.2.9", comparedTo: "2.2.0"), "Nor should nine of them")
        #expect(Changelog.isFeatureRelease("2.3.0", comparedTo: "2.2.0"), "A minor release should")
        #expect(Changelog.isFeatureRelease("3.0.0", comparedTo: "2.2.0"), "So should a major one")
        #expect(Changelog.isFeatureRelease("2.3.0", comparedTo: "2.2.7"), "Across accumulated hotfixes too")
    }

    /// The badge and the sheet ask different questions, and the hotfix case is
    /// exactly where they must disagree: something *is* unseen, and it is still
    /// not worth interrupting anyone for.
    @Test("the auto-present rule is strictly narrower than the badge rule")
    func autoPresentIsNarrowerThanTheBadge() {
        let afterAHotfix = ChangelogRelease(version: "2.2.1", entries: [])
        #expect(afterAHotfix.isUnseen(since: "2.2.0"), "A hotfix is still unseen, so it still badges")
        #expect(!Changelog.isFeatureRelease("2.2.1", comparedTo: "2.2.0"), "…but it does not present")
    }

    @Test("no version is a feature release against an unrecorded one")
    func emptyLastSeenNeverAutoPresents() {
        #expect(!Changelog.isFeatureRelease("2.3.0", comparedTo: ""))
        #expect(!Changelog.isFeatureRelease("99.0.0", comparedTo: ""))
        #expect(!Changelog.hasUnseenFeatureRelease(since: ""), "A fresh install must not meet a sheet")
    }

    @Test("a reader on the newest release is not auto-presented")
    func latestNeverAutoPresents() {
        #expect(!Changelog.hasUnseenFeatureRelease(since: Changelog.latestVersion))
        #expect(Changelog.hasUnseenFeatureRelease(since: "0.0.1"))
    }

    /// A two-component prefix, so a version written without its patch compares
    /// equal to the same one written with a zero.
    @Test("2.2 and 2.2.0 are the same feature version")
    func missingPatchCompaesEqual() {
        #expect(!Changelog.isFeatureRelease("2.2", comparedTo: "2.2.0"))
        #expect(!Changelog.isFeatureRelease("2.2.0", comparedTo: "2.2"))
    }

    /// Not a style rule - the version is printed verbatim as each section's
    /// heading and is meant to be the same string the App Store and Settings'
    /// Version row show, so a localized or padded one would read as a different
    /// release. It is also what `releasesAreOrdered` parses.
    @Test("versions are plain dotted numbers")
    func versionsAreWellFormed() {
        for release in Changelog.releases {
            let parts = release.version.split(separator: ".", omittingEmptySubsequences: false)
            #expect(
                parts.count == 3 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) },
                "\(release.version) is not a marketing version"
            )
        }
    }
}
