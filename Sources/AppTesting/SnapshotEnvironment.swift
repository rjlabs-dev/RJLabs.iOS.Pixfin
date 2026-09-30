#if os(iOS)
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

/// Light / dark color-scheme axis for snapshot test parameterization.
public enum Theme: String, CaseIterable, Sendable {
    case light, dark
    public var colorScheme: ColorScheme { self == .light ? .light : .dark }
    public var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
    public var label: String { rawValue }
}

/// iPhone / iPad axis for snapshot test parameterization.
///
/// Exposes both `config: ViewImageConfig` (for `.image(on: device.config, ...)`)
/// and `width: CGFloat` (for `.frame(width: device.width).image(layout: .sizeThatFits, ...)`).
/// Pick whichever the snapshot strategy needs — `config` for viewport-bounded
/// snapshots, `width` for `.sizeThatFits` snapshots of scrollable content.
///
/// **The iPhone case is the narrowest canvas the app runs on, deliberately.**
/// A snapshot baseline's job is to catch content that no longer fits, so the
/// axis is worth nothing unless it renders the device where things stop fitting
/// first — 375pt (iPhone 12/13 mini, and the same width as the SE) rather than
/// the 390pt of a 13 Pro. Every wider iPhone has slack the mini doesn't, so a
/// layout that holds here holds everywhere; the reverse isn't true, which is how
/// a too-long localized string can pass the suite and still clip on a real phone.
public enum DeviceConfig: String, CaseIterable, Sendable {
    case iPhone, iPad

    public var config: ViewImageConfig {
        switch self {
        // No `iPhone12Mini` preset exists, but the 12 mini and 13 mini are the
        // same 5.4" canvas — 375 × 812 @3x, same notch, same safe-area insets —
        // so this config *is* the iPhone 12 mini.
        case .iPhone: return .iPhone13Mini
        case .iPad:   return .iPadPro12_9
        }
    }

    public var width: CGFloat {
        switch self {
        case .iPhone: return 375   // iPhone 12 mini portrait
        case .iPad:   return 1024  // iPad Pro 12.9 portrait
        }
    }

    /// The scale a real device of this class reports, and so the scale a layout
    /// that reads `\.displayScale` should be modelled at.
    ///
    /// The axis is otherwise width-only, and the runner rasterizes at whatever
    /// the host simulator's screen scale happens to be - which is why the
    /// recorded iPad images are a 3x render of a 1024 pt canvas rather than the
    /// 2x a real iPad would produce. That was harmless while no layout read the
    /// scale. It stopped being harmless the moment one did: an image capped at
    /// its own resolution lands at a different width on a 2x host than on a 3x
    /// one, so its baseline would silently depend on which simulator recorded
    /// it. A suite whose layout reads the scale pins it from here instead.
    public var displayScale: CGFloat {
        switch self {
        case .iPhone: return 3
        case .iPad:   return 2
        }
    }

    public var label: String { rawValue }

    /// The device a picture of this class of device draws (`MockupDevice`), for a suite that pins
    /// the device onboarding's first page draws (`OnboardingScreenContent.forcedDevice`).
    public var mockupDevice: MockupDevice {
        switch self {
        case .iPhone: .iPhone
        case .iPad:   .iPad
        }
    }
}

/// Language axis for snapshot test parameterization.
///
/// Applied through `snapshotLanguage(_:)` below rather than by callers reaching
/// for `.environment(\.locale, …)` directly, so the mechanism lives in one place
/// if forcing a language ever needs more than the environment locale.
///
/// **Deliberately not crossed with `Theme` / `DeviceConfig` on existing suites.**
/// What a language snapshot tests is whether longer localized strings still fit
/// the space budgeted for them — which is independent of colour scheme and
/// largely of device, so crossing it with both would multiply the baseline count
/// for near-zero extra signal. Add it as its own single-theme test, and only on
/// layouts whose canvas can't grow (widget families, watch complications, watch
/// pages). Scrollable screens just get taller in another language, so a baseline
/// there tells you nothing.
///
/// Note this verifies *layout*, never translation correctness: an image diff can
/// show that copy changed, never that it is right.
public enum SnapshotLanguage: String, CaseIterable, Sendable {
    case en
    /// German. The clearest case yet that the aggregate is the wrong measure:
    /// its median is 1.12× English — *below* French's 1.19× and level with
    /// Spanish and Portuguese — yet its tail is the most punishing in the set,
    /// and it lands on the two most constrained canvases in the app.
    /// "Ausgewachsen" is 2.0× every other locale's terminal growth stage
    /// ("Mature" / "Maduro"), and that string renders both in the watch
    /// complication and in the day-counter line that shares a row with four
    /// quick-stat pills. "Einstellungen" is 1.62× the others on the tab-bar
    /// label — and unlike Spanish, which can pick Apple's short "Ajustes",
    /// German has no shorter option, since "Einstellungen" *is* Apple's own.
    /// "Kampffisch" is 2.0× a species name every other locale leaves as the
    /// untranslated "Betta", so German is the only language where that gallery
    /// caption has length at all. Compound nouns are why: German builds one
    /// long word where Romance languages use short ones with spaces to break at.
    case de
    /// Spanish. Earns an axis for a different reason than French does. Measured
    /// across the catalogs, Spanish is *shorter* than French on balance (median
    /// 0.97× its length), so the aggregate expansion French already covers. What
    /// it does not cover is where Spanish runs longer: short labels in containers
    /// that cannot grow — "Suscripción activa" is 3.0× the French Settings status
    /// label, "Sonido desactivado" 2.0× a quick-stat pill caption, "Caballito de
    /// mar" 1.6× a species name that has to fit a watch complication.
    /// Those are exactly the surfaces a language baseline exists to police.
    /// Covers every Spanish-speaking market on one set of baselines — an `es-MX`
    /// or `es-419` device resolves to the same `es` catalog, since region
    /// sub-tags fall back within a language.
    case es
    /// French. Earns an axis where Traditional Chinese does not: French copy runs
    /// roughly 15–25% longer than the English it is translated from, which is
    /// precisely the overflow a language baseline exists to catch. Covers every
    /// French-speaking market on one set of baselines — a `fr-CA` device resolves
    /// to the same `fr` catalog, since region sub-tags fall back within a language.
    case fr
    /// Italian. The fourth Romance language on the axis, and by the aggregate the most
    /// redundant-looking yet: its median is 1.18× English, a hair *under* French's 1.19×
    /// and level with Spanish and Portuguese. Its tail lands somewhere none of those three
    /// reach: the **tab bar**, where it is the widest in the catalog at 28 characters
    /// across the three labels ("Acquario" · "Galleria" · "Impostazioni") against German's
    /// 26 and French's 23. That is a different failure mode from German's: German pressures
    /// the bar with one long compound, Italian with three medium labels at once, which is
    /// what a three-slot bar distributing its width actually breaks on. And like German,
    /// Italian has no escape hatch, since where Spanish can reach for Apple's short "Ajustes",
    /// Apple's Italian for Settings *is* "Impostazioni". It also carries the longest
    /// day-counter line (27 against a 24-25 field) and ties French for the longest gallery
    /// caption ("Murena fiocco di neve · 10 giorni"), both canvases that cannot grow.
    /// Covers Italy, Switzerland and San Marino on one set of baselines; an `it-CH` device
    /// resolves to the same `it` catalog, since region sub-tags fall back within a language.
    case it
    case ja
    /// Portuguese. On the aggregate it looks redundant — its median length is
    /// 1.14× English, *below* French's 1.19× and level with Spanish — but the
    /// aggregate is the wrong measure, and its tail lands squarely on canvases
    /// that cannot grow: "O progresso de água e passos do seu aquário." is 1.3×
    /// the longest of the other two on the watch-complication description,
    /// "Totalmente crescido" 2.1× on the share-card banner, "Água-viva-da-lua"
    /// and "acará-bandeira" run past every other rendering of those species
    /// names, and "Compartilhar" is the longest Share label in the catalogs.
    /// Covers Brazil and Portugal on one set of baselines — a `pt-BR` or `pt-PT`
    /// device resolves to the same `pt` catalog, since region sub-tags fall back
    /// within a language.
    case pt
    /// Simplified Chinese. The raw value must match the String Catalog's own
    /// language code exactly — both the `Locale` and the baseline directory are
    /// derived from it, so a mismatch silently records the wrong language into a
    /// plausibly-named folder.
    case zhHans = "zh-Hans"

    public var locale: Locale { Locale(identifier: rawValue) }
    public var label: String { rawValue }

    /// Themes to capture for this language.
    ///
    /// English carries the full light/dark matrix; every other language renders
    /// **light only**. A language baseline asks whether the copy still *fits*,
    /// and fit doesn't depend on colour scheme — light/dark is already covered
    /// in English — so crossing the two axes would double the baseline count for
    /// no new signal. Loop this rather than `Theme.allCases` in any suite that
    /// takes a language.
    public var themes: [Theme] { self == .en ? Theme.allCases : [.light] }

    /// Devices to capture for this language and theme.
    ///
    /// The axes multiply out to 2 themes x 2 devices x 8 languages per frame.
    /// What actually renders is nine of those thirty-two cells:
    ///
    ///     en    light   iPhone
    ///     en    dark    iPad
    ///     rest  light   iPhone
    ///
    /// Two cuts get there, and each drops a cell that cannot fail on its own.
    ///
    /// **Non-English never renders iPad.** A language baseline exists to catch a
    /// string that no longer fits, and `DeviceConfig` already picks the iPhone
    /// case as the narrowest canvas the app runs on - so a layout that holds
    /// there holds on the iPad, which has 2.7x the width for the same string.
    /// The reverse is what a baseline is for, and the iPad cannot report it.
    ///
    /// **English pairs the two axes diagonally instead of crossing them.** Device
    /// and theme test different things - device tests whether the layout fits,
    /// theme tests whether the colour tokens resolve - and neither depends on the
    /// other, so covering each axis once is enough and the full product is three
    /// restatements of two facts. light/iPhone is the canonical narrow-canvas
    /// layout check; dark/iPad carries the dark palette and the wide layout in
    /// one image. Cross them instead and you pay four renders for the same two
    /// signals.
    ///
    /// The residual risk is a bug that needs *both* halves of a dropped cell -
    /// a colour that only misresolves in the wide layout, say. Nothing in the app
    /// picks its palette off the size class, so that pairing is not currently
    /// reachable; a suite that ever does size-class-dependent theming should take
    /// the full cross locally rather than widen this.
    ///
    /// Loop this rather than `DeviceConfig.allCases` in any suite that takes a
    /// language, nested inside the `themes` loop.
    public func devices(for theme: Theme) -> [DeviceConfig] {
        self == .en && theme == .dark ? [.iPad] : [.iPhone]
    }
}

/// Per-language snapshot directory: `__Snapshots__/<SuiteFile>/<language>/`.
///
/// Mirrors swift-snapshot-testing's own default derivation (the test file's
/// directory + `__Snapshots__` + the file's base name) and appends the language,
/// so each language's baselines sit in their own folder and the image *names*
/// stay free to describe the rest of the matrix. Reviewing a translation's
/// layout is then a matter of browsing one directory.
///
/// `file` defaults to the **caller's** path, since default arguments are
/// evaluated at the call site — pass it explicitly only from another helper.
public func snapshotDirectory(
    _ language: SnapshotLanguage,
    file: StaticString = #filePath
) -> String {
    let fileURL = URL(fileURLWithPath: "\(file)", isDirectory: false)
    return fileURL
        .deletingLastPathComponent()
        .appendingPathComponent("__Snapshots__")
        .appendingPathComponent(fileURL.deletingPathExtension().lastPathComponent)
        .appendingPathComponent(language.rawValue)
        .path
}

/// `assertSnapshot`, but writing into the language's own baseline directory.
///
/// The library's `assertSnapshot` doesn't forward a `snapshotDirectory` (only
/// the lower-level `verifySnapshot` takes one), and a path can't be smuggled
/// through `named:` because the identifier is sanitized with `\W+ → -`. So this
/// mirrors `assertSnapshot`'s own body — verify, then report the failure — with
/// the directory threaded in. The failure goes to `Issue.record` rather than the
/// library's `recordIssue`, which lives in its `Internal/` folder and isn't
/// dependable API; these suites all run under swift-testing, so it's the same
/// call `recordIssue` would make.
///
/// `filePath` is forwarded to `snapshotDirectory(_:file:)` so the baselines
/// resolve against the *calling test file*, not this one.
public func assertSnapshot<Value, Format>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, Format>,
    named name: String? = nil,
    language: SnapshotLanguage,
    record: SnapshotTestingConfiguration.Record? = nil,
    timeout: TimeInterval = 5,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    let failure = verifySnapshot(
        of: try value(),
        as: snapshotting,
        named: name,
        record: record,
        snapshotDirectory: snapshotDirectory(language, file: filePath),
        timeout: timeout,
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
    guard let message = failure else { return }
    Issue.record(
        Comment(rawValue: message),
        sourceLocation: SourceLocation(
            fileID: fileID.description,
            filePath: filePath.description,
            line: Int(line),
            column: Int(column)
        )
    )
}

extension View {
    /// Renders the view as the given language for snapshotting.
    ///
    /// SwiftUI resolves a `LocalizedStringKey` passed to `Text(_:bundle:)`
    /// against the environment locale, so setting it swaps the localization the
    /// view draws. Strings resolved eagerly through `String(localized:)` do
    /// **not** follow this — notably any `static let` localized constant, which
    /// resolves once per process and stays in the test runner's language. Views
    /// whose copy comes from those constants will render mixed-language and are
    /// not worth snapshotting per language until the constants take a locale.
    public func snapshotLanguage(_ language: SnapshotLanguage) -> some View {
        environment(\.locale, language.locale)
    }
}
#endif
