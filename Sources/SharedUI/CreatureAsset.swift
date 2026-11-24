import Models
import SwiftUI
import UIKit

/// Finds the creature art catalog's resource bundle inside whichever product
/// this code is running in, without linking it.
///
/// **`SharedUI` deliberately does not depend on `CreatureArt`.** It is linked by
/// every product in the app - the widget extension, the watch app, the watch
/// complication - and Xcode copies an SPM resource bundle into *every product
/// that links its target*, static or dynamic alike. A compile-time dependency
/// here therefore shipped the ~93 MB catalog into all of them: the watch variant
/// hit 213 MB against App Store Connect's 75 MB ceiling, and the widget
/// extension carried a second full copy of it inside the app.
///
/// Resolving by name at runtime inverts that. Linking `CreatureArt` becomes a
/// statement about *which product ships the art* rather than which code can
/// call this, so only `Root` (the app) and `AppTesting` (test bundles) declare
/// it, and the products that must stay small simply do not. Where the bundle is
/// absent this is `nil`, `uiImage(_:)` returns `nil`, and every call site takes
/// the `symbolPlaceholder` fallback it already had.
///
/// **The cost is that the dependency is no longer compile-time checked**, and it
/// is worth being precise about what does and does not catch a mistake. A new
/// target that renders sprites and forgets to ship the catalog gets silent
/// placeholders rather than a build error.
///
/// `CreatureSpriteAtlasTests` and `CreatureSpriteResolutionTests` assert that
/// every shipped species resolves every growth stage - but only inside the test
/// bundle they run in, which gets the catalog from `AppTesting`. **They prove
/// the naming convention holds; they cannot prove the app ships the art**, and
/// no automated check does. That one is verified by looking: the App Store
/// screenshot deck and the tank scene both render real creatures, so a build
/// that lost the catalog would be obvious on the first screen. Keep the linker
/// list in `Package.swift` short and deliberate rather than relying on tests to
/// notice.
private enum CreatureArtBundleLocator {

    /// SwiftPM names a target's resource bundle `<PackageName>_<TargetName>`.
    /// Both halves are `CreatureArt` here, and renaming either without changing
    /// this string is what the sprite-resolution tests exist to catch.
    private static let bundleName = "CreatureArt_CreatureArt.bundle"

    static let resolved: Bundle? = {
        // `Bundle(for:)` gives the product this code was linked into - the app
        // bundle in the app, the `.xctest` under test - because `SharedUI` is
        // statically linked into each. `Bundle.main` covers the app-extension
        // case, where it is the appex itself.
        let candidates = [
            Bundle(for: BundleToken.self).resourceURL,
            Bundle.main.resourceURL,
            Bundle.main.bundleURL,
        ]
        for base in candidates {
            guard
                let url = base?.appendingPathComponent(bundleName),
                let bundle = Bundle(url: url)
            else { continue }
            return bundle
        }
        return nil
    }()

    /// Only exists to give `Bundle(for:)` a class in this module.
    private final class BundleToken {}
}

/// The image-asset naming convention for creatures — the single place that
/// maps a `Species` to its asset-catalog names.
///
/// `Species.id` is the only source of truth and is itself kebab-case
/// (`gulper-eel`), so the id *is* the asset prefix — no transform. Every
/// name is derived from it; there is no per-species override. One folder
/// per creature lives in the `CreatureArt` package, under
/// `Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<id>/`:
///
///   - `<id>-hero`      stylized card image (Encyclopedia, picker, share)
///   - `<id>-<stage>`   growth-stage sprite for the tank scene
///   - `<id>-photo`     real-world photograph (Encyclopedia)
///
/// A purchased colour morph adds its variant id as an infix, on the same
/// derive-from-the-id rule:
///
///   - `<id>-<variant>-hero`     e.g. `goldfish-shubunkin-hero`
///   - `<id>-<variant>-<stage>`  e.g. `goldfish-shubunkin-mature`
///
/// `<stage>` is `GrowthStage.id` verbatim — stage ids are kebab-case too
/// (`sub-adult`), so they map directly with no transform. `hero` and
/// `photo` are reserved tokens — no growth-stage id uses them, so names
/// never collide.
public enum CreatureImageKind: Hashable, Sendable {
    case hero
    case photo
    case stage(GrowthStage)
}

extension Species {

    /// Catalog key for this species' common name, in SharedUI's catalog.
    ///
    /// Exposed so callers can build a `Text` and let the name resolve against
    /// the environment locale, rather than resolving it eagerly through
    /// `displayName`.
    public var displayNameKey: String { "Species.\(id).Name" }

    /// The species' display name **for rendering** — the single canonical common
    /// name shown to the user (e.g. "Giant squid", "Moon jellyfish" - English
    /// common names are sentence case, and each locale carries its own). Every
    /// surface that labels a species (gallery, species picker, stats records,
    /// watch, widget) uses this, so the name stays consistent and never leaks
    /// the raw kebab `id`.
    ///
    /// Prefer this over `displayName`: it defers the lookup to render time, so
    /// the name follows the environment locale like the copy around it. The
    /// eager form is why species names rendered in English inside otherwise
    /// fully-Japanese screens.
    public var displayNameText: Text {
        Text(LocalizedStringKey(displayNameKey), bundle: .module)
    }

    /// "Your goldfish has fully matured.": the line under "Tank complete!" on the completed tank,
    /// and on the paywall showcase's drawing of it, with the species named as that sentence
    /// wants it (`Tank.Species.<id>`, which carries its own article or possessive in German,
    /// Italian and Portuguese, unlike `displayNameText`).
    ///
    /// Two traps shape it. The key is built at runtime, so it reaches `LocalizedStringKey` as a
    /// `String` variable: written inline, `LocalizedStringKey("Tank.Species.\(id)")` picks the
    /// interpolation overload, asks for `Tank.Species.%@` and draws the formatted key. And the
    /// name stays a `Text` interpolated into the sentence rather than a resolved `String`, since
    /// `String(localized:)` reads the process language and once put the English "goldfish"
    /// inside a German sentence. The eager lookup below only probes whether the species has an
    /// entry at all, and draws its raw id where it has none, as the gallery cell does.
    public var maturedLineText: Text {
        let key = "Tank.Species.\(id)"
        let name: Text = String(localized: String.LocalizationValue(key), bundle: .module) != key
            ? Text(LocalizedStringKey(key), bundle: .module)
            : Text(verbatim: id)
        return Text("Tank.Completion.Subtitle \(name)", bundle: .module)
    }

    /// The species' display name as an already-resolved `String`.
    ///
    /// Resolves against the **process** language, not the environment locale, so
    /// it must not be used for anything drawn on screen — use `displayNameText`.
    /// It stays for the cases with no environment to read: the name a creature
    /// with no suggested name falls back to, share-sheet text, and accessibility
    /// labels.
    ///
    /// Falls back to the title-cased id (`giant-squid` → "Giant Squid") if a
    /// name hasn't been added yet, so a new species still reads sensibly rather
    /// than surfacing its id.
    public var displayName: String {
        let fallback = id.split(separator: "-")
            .map { String($0).capitalized }
            .joined(separator: " ")
        return Bundle.module.localizedString(forKey: displayNameKey, value: fallback, table: nil)
    }

    /// Catalog key for the pet name the naming fields suggest for this species, in
    /// SharedUI's catalog: "Pip" for a guppy, "Spud" for a sea pig.
    public var suggestedNameKey: String { "Species.\(id).SuggestedName" }

    /// The suggested pet name **for rendering**: the placeholder the new-tank flow's
    /// naming step and the onboarding tour's naming page show in their empty field.
    /// Deferred to render time, as `displayNameText` is, so it follows the
    /// environment locale. `nil` for a species with no suggestion in the catalog,
    /// where the field falls back to its own descriptive placeholder rather than
    /// drawing the raw key.
    ///
    /// **A name, never the animal's word for itself.** The fields used to open filled
    /// in with the species' display name, so a creature nobody renamed was called
    /// "Guppy", and in Portuguese a gallery cell could read "Pirarucu" over the
    /// caption "Pirarucu · 13 dias". Each suggestion is adapted per language rather
    /// than translated, and `SpeciesSuggestedNameTests` holds it to differing from
    /// every species name and every other suggestion in that language.
    public var suggestedNameText: Text? {
        guard suggestedName != nil else { return nil }
        return Text(LocalizedStringKey(suggestedNameKey), bundle: .module)
    }

    /// The suggested pet name as an already-resolved `String`, or `nil` with none in
    /// the catalog.
    ///
    /// Resolves against the **process** language, as `displayName` does, so it is for
    /// data rather than for drawing: the name a tank nobody named is given
    /// (`defaultCompanionName`), and the check whether a typed name is the suggestion.
    /// Probed with a sentinel default, since `localizedString(forKey:value:table:)`
    /// hands the default back for a missing key rather than failing.
    public var suggestedName: String? {
        let missing = "\u{1}"
        let name = Bundle.module.localizedString(forKey: suggestedNameKey, value: missing, table: nil)
        return name == missing || name.isEmpty ? nil : name
    }

    /// Whether `name` is this species' suggestion, typed out: the same letters, whatever
    /// the case, accents or character width. `false` for a species with none.
    ///
    /// For data rather than drawing - whether the suggestions are names people keep, and
    /// whether the onboarding tour's name field still holds the suggestion it was prefilled
    /// with - so it reads the process language, as `defaultCompanionName` does.
    public func isSuggestedName(_ name: String) -> Bool {
        guard let suggestion = suggestedName else { return false }
        let typed = name.trimmingCharacters(in: .whitespaces)
        return typed.compare(suggestion, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) == .orderedSame
    }

    /// The name a creature carries when nobody has typed one: its suggested pet
    /// name, made into something a creature name is allowed to be.
    ///
    /// Two surfaces hand it out: a tank started straight from a creature chosen on
    /// the paywall's own carousel, which nobody has named, is given it outright, to
    /// be renamed from the tank's name button like any other; and the onboarding
    /// tour's naming page opens with it in its field, ready to keep or type over.
    /// The new-tank flow's field opens empty with the suggestion as its placeholder. A walk reminder
    /// for a tank whose name is somehow blank falls back to it too.
    ///
    /// Eager, like `suggestedName`, because a name is data the tank persists rather
    /// than copy drawn on screen. A species with no suggestion falls back to its
    /// display name, verbatim rather than re-cased: each catalog carries its own
    /// locale's casing, so capitalizing per word would mangle the other eight.
    ///
    /// Clamped for the reason a typed name is. No suggestion comes close to the
    /// limit; it is here so a fallback display name long in some locale cannot be
    /// handed out as a name the rename field would then refuse to extend.
    public var defaultCompanionName: String {
        Tank.sanitizedCompanionName(suggestedName ?? displayName)
    }

    /// The asset-catalog name for one of this creature's images, per the
    /// project image-naming convention. Pure function of `id` (plus the
    /// stage id for `.stage`, and the variant id when one is passed).
    ///
    /// `variant` is a defaulted parameter rather than a new `CreatureImageKind`
    /// case because enum associated values cannot carry defaults, so a case
    /// would have to be pattern-matched at every one of the twenty-odd call
    /// sites that only ever want canonical art.
    public func assetName(_ kind: CreatureImageKind, variant: String? = nil) -> String {
        let stem = variant.map { "\(id)-\($0)" } ?? id
        switch kind {
        case .hero:
            return "\(stem)-hero"
        case .photo:
            return "\(stem)-photo"
        case .stage(let stage):
            return "\(stem)-\(stage.id)"
        }
    }

    /// `UIImage` for SpriteKit / `SKTexture` use. `nil` when the imageset
    /// hasn't shipped yet, and `nil` for everything in a product that does not
    /// ship the art catalog - callers fall back to `symbolPlaceholder`.
    ///
    /// Uses the `with:` (`UIImage.Configuration?`) initializer rather than
    /// `compatibleWith:` (`UITraitCollection?`): the latter is iOS/tvOS-only,
    /// while `with:` is available on watchOS too, and these sprites are
    /// universal + mode-invariant so a nil configuration resolves the same
    /// image on every platform.
    /// A variant that has no imageset falls back to the **canonical sprite**,
    /// never to `symbolPlaceholder`. A half-delivered morph should look like
    /// the species, not like missing art - and the morph gate
    /// (`resolvesEveryStage(variant:)`) is what stops anyone being sold one in
    /// that state to begin with.
    public func uiImage(_ kind: CreatureImageKind, variant: String? = nil) -> UIImage? {
        // `nil` for every species in any product that does not ship the catalog
        // - the widget extension, the watch app, the watch complication. That is
        // a deliberate answer rather than a missing-asset signal: both of those
        // surfaces render the one sprite they need from `CreatureSpriteCache`
        // and fall back to `symbolPlaceholder` until it lands.
        guard let bundle = CreatureArtBundleLocator.resolved else { return nil }
        if let variant,
           let art = UIImage(named: assetName(kind, variant: variant), in: bundle, with: nil) {
            return art
        }
        return UIImage(named: assetName(kind), in: bundle, with: nil)
    }

    /// SwiftUI `Image` for the asset, or `nil` when the imageset hasn't
    /// shipped — callers fall back to `symbolPlaceholder`.
    public func image(_ kind: CreatureImageKind, variant: String? = nil) -> Image? {
        uiImage(kind, variant: variant).map(Image.init(uiImage:))
    }

    /// Whether every one of this species' growth stages resolves a dedicated
    /// imageset for `variant` - the gate the morph sheet is conditioned on.
    ///
    /// This deliberately does **not** go through `uiImage`, which falls back to
    /// the canonical sprite and so would report every variant as complete. It
    /// probes the variant name directly.
    ///
    /// Gating the morphs on this is what lets the morph catalog ship before its
    /// art: the app can never offer a creature it cannot draw, the entries land
    /// now, and the art delivery turns the morph on by itself with no second
    /// code change. It is also the project's "never hand-keep a list of what is
    /// on disk" rule applied as a runtime check rather than a maintained array.
    ///
    /// Every stage, not just the terminal one, so a creature wearing the morph is
    /// drawn in it at every stage of its tank rather than only at the very end.
    public func resolvesEveryStage(variant: String) -> Bool {
        guard let bundle = CreatureArtBundleLocator.resolved else { return false }
        guard !growthStages.isEmpty else { return false }
        return growthStages.allSatisfy { stage in
            UIImage(named: assetName(.stage(stage), variant: variant), in: bundle, with: nil) != nil
        }
    }
}

// MARK: - Morph names

extension CreatureVariant {

    /// The morph's display name, deferred to render time exactly as
    /// `Species.displayNameText` is - so it follows the environment locale
    /// rather than the process language.
    public var displayNameText: Text { Self.displayNameText(id: id) }

    /// The same, for a caller holding only the id.
    ///
    /// A `Tank` and a `GalleryRecord` store the id and nothing else, and naming
    /// the morph a creature is wearing is the one thing they need it for - so
    /// the two screens that describe a creature can put the variety's name at
    /// the top without resolving the catalog entry behind it.
    public static func displayNameText(id: String) -> Text {
        Text(LocalizedStringKey(displayNameKey(id: id)), bundle: .module)
    }
}

// MARK: - Species caption

extension Species {

    /// "Goldfish · *Carassius auratus*" as **one** `Text`, so the pair wraps as
    /// a single line rather than breaking into two.
    ///
    /// Built by interpolating the two halves into a localized format rather than
    /// concatenating them with `+`, which iOS 26 deprecates. The separator earns
    /// the round trip on its own, though: `ja` joins with the fullwidth `・` and
    /// no spaces, exactly as the roster row's caption already does, so a ` · `
    /// hardcoded in Swift was wrong there before the deprecation ever arrived.
    ///
    /// Both `zh` catalogs take the spaced `·` (U+00B7) instead, not `・`. That
    /// is the Chinese 间隔号; `・` is the katakana middle dot and is Japanese.
    /// Every other separator in those two catalogs already spelled it that way -
    /// the roster row's caption included - and this string was the single
    /// exception, which is how it read as a stray Japanese glyph.
    ///
    /// The font goes on each half rather than on the result: applied to the
    /// whole thing it can clear a trait a segment set for itself, and the
    /// binomial's italic is the one thing this line cannot lose.
    public func nameWithScientificNameText(font: Font) -> Text {
        Text(
            "Species.NameWithScientific \(displayNameText.font(font)) \(Text(verbatim: scientificName).font(font.italic()))",
            bundle: .module
        )
    }
}
