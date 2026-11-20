import Foundation
import SwiftUI

/// Something the diver says, beside it (`DiverLineView`).
///
/// The diver is Pixfin, the app's own name, and always speaks as itself, in the first person:
/// a line never calls it "the diver". The name is never translated, and no word in any language
/// may agree with it, so nothing gives it a gender.
///
/// Each line is resolved as an attributed string with its hero - here the companion's name -
/// in the accent colour, so one value gives both the text drawn and the words the shared reveal
/// counts and lands larger (`RevealedWords`). It is resolved when it is drawn, in the locale the
/// view is drawn in, never stored resolved.
public enum DiverLine: Hashable, Sendable {

    /// The greeting on the "Meet Pixfin" page: "Hi {name}! I'm Pixfin, your diving buddy.",
    /// `name` being the companion's. Its catalog key is the line it was first written as and stays
    /// that, frozen; the catalog holds today's words under it.
    case greeting(name: String)
    /// The first line on the building page: "Let's grow {name} together. I'll be here for every
    /// milestone.", `name` being the companion's.
    case growTogether(name: String)
    /// The tank visit's hello while the tank cannot read steps: "Hi {name}! Your steps aren't
    /// reaching the tank yet. The note below shows how to fix that.", `name` being the
    /// companion's. It points at the connect note under the steps bar rather than naming a
    /// place in Settings, since that note says what to do on each device (an iPad has no step
    /// counter of its own).
    case stepsAccessNeeded(name: String)
    /// A line from the tank visits' pool, as `DiverLinePicker` picks it.
    case pooled(DiverPooledLine)

    /// The line in `locale`, its hero in the accent.
    public func text(locale: Locale) -> AttributedString {
        switch self {
        case let .greeting(name):
            Self.localized("Hi \(Self.highlight(name))! I’m your new diving buddy.", locale: locale)
        case let .growTogether(name):
            Self.localized("Let’s grow \(Self.highlight(name)) together. I’ll be here for every milestone.", locale: locale)
        case let .stepsAccessNeeded(name):
            Self.localized(
                "Hi \(Self.highlight(name))! Your steps aren’t reaching the tank yet. The note below shows how to fix that.",
                locale: locale
            )
        case let .pooled(line):
            line.text(locale: locale)
        }
    }

    /// `value` from the Diver catalog in `locale`, the lookup `Text` makes.
    static func localized(_ value: String.LocalizationValue, locale: Locale) -> AttributedString {
        AttributedString(localized: LocalizedStringResource(
            value,
            locale: locale,
            bundle: .atURL(Bundle.module.bundleURL)
        ))
    }

    /// `value` as the line's hero: the accent colour, which the reveal reads as a hero word.
    static func highlight(_ value: String) -> AttributedString {
        var highlighted = AttributedString(value)
        highlighted.swiftUI.foregroundColor = Color.accentColor
        return highlighted
    }
}
