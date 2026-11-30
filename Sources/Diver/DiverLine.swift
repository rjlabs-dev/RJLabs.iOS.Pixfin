import Foundation
import SwiftUI

/// When keeping up today's walk brings the companion's next stage (`DiverLine.walkProjection`).
public enum WalkProjectionDay: Hashable, Sendable {
    /// Finishing today's walk crosses the line.
    case today
    case tomorrow
    /// Two to six days out, no later than `date`: "by Thursday", its weekday in the line's
    /// language.
    case by(Date)
}

/// Something the diver says, beside it (`DiverLineView`).
///
/// The diver is Pixfin, the app's own name, and always speaks as itself, in the first person:
/// a line never calls it "the diver". The name is never translated, and no word in any language
/// may agree with it, so nothing gives it a gender.
///
/// The diver talks to the reader, never to the companion: the companion is someone the two of them
/// look after, named in a line as the one it is about.
///
/// Each line is resolved as an attributed string with its hero - here the companion's name -
/// in the accent colour, so one value gives both the text drawn and the words the shared reveal
/// counts and lands larger (`RevealedWords`). It is resolved when it is drawn, in the locale the
/// view is drawn in, never stored resolved.
public enum DiverLine: Hashable, Sendable {

    /// The greeting on the "Meet Pixfin" page, to the reader: "Hi! I'm Pixfin, your diving
    /// buddy." It names no one: the companion is named in the sentence under it.
    case greeting
    /// The first line on the building page: "Let's grow {name} together. I'll be here for every
    /// milestone.", `name` being the companion's.
    case growTogether(name: String)
    /// The tank visit's hello while the tank cannot read steps, to the reader: "Hi! Your steps
    /// aren't reaching {name} yet. The note below shows how to fix that.", `name` being the
    /// companion's. It points at the connect note under the steps bar rather than naming a
    /// place in Settings, since that note says what to do on each device (an iPad has no step
    /// counter of its own).
    case stepsAccessNeeded(name: String)
    /// The onboarding commit page, before the hold: "Ready to walk with {name}? Hold the button
    /// and watch!"
    case commitReady(name: String)
    /// The commit page's hold, its first stretch: "Keep holding! {name} is warming up."
    case commitHolding(name: String)
    /// The commit page's hold, past a third: "Look at {name} go! Don't let go."
    case commitHalfway(name: String)
    /// The commit page's hold, its last stretch: "Almost there! Hold on tight!"
    case commitAlmost
    /// The commit page's hold let go before it was complete: "Hold again! {name} was just getting
    /// started." Never a reproach: the hold simply runs back.
    case commitLetGo(name: String)
    /// The commit page's hold complete: "{name} loves walking with you! Your first walk starts
    /// today."
    case commitDone(name: String)
    /// The tank visit's offer of the widget how-to, after its hello on the tank the onboarding
    /// tour handed over to, to the reader: "You wanted {name} outside the app too. Want me to
    /// show you how?", `name` being the companion's. It answers the tour's placement page, where
    /// the reader said where they want their companion, and the tank draws two buttons under it.
    case widgetSuggestion(name: String)
    /// The reader turned the widget how-to down: "No problem! The how-to is in Settings whenever
    /// you want it." Never a reproach; Settings' Widgets section opens the same how-to.
    case widgetSuggestionDeclined
    /// The tip said once, after the first hello the buddy ever says on the tank, to the reader:
    /// "Psst! Tap me any time and I'll tell you more." A tap on the resting diver is a visit
    /// with another line, and nothing else on the tank says so.
    case tapTip
    /// The onboarding tour's step after the tap tip, to the reader: "Want to hear my voice? I can
    /// read my lines aloud." The tank draws two buttons under it.
    case voiceOffer
    /// The reader turned the voice on from the offer: "Voice on! You can switch it off any time
    /// in Settings." The first line said aloud.
    case voiceTurnedOn
    /// The reader said "Not now" to the offer: "No problem! You can turn my voice on any time in
    /// Settings."
    case voiceDeclined
    /// Made once after the onboarding tour, to a reader with the sound off: "Want to hear the
    /// water? I can turn the sound on." The tank draws two buttons under it.
    case soundOffer
    /// The reader turned sound on from the offer: "Sound on! You can switch it off any time in
    /// Settings."
    case soundTurnedOn
    /// The reader said "Not now" to the offer: "No problem! You can turn the sound on any time
    /// in Settings."
    case soundDeclined
    /// The single tap's demo, on a later day than the camera's, to the reader: "One more trick!
    /// Tap {name} once to open the details. Watch!", `name` being the companion's. The diver then
    /// shows it: swims to the companion, taps it, and rides a pretend sheet up and pushes it
    /// away again.
    case creatureTapDemo(name: String)
    /// The double tap's demo, on a later day than the last demo, to the reader: "Want to see a
    /// trick? Tap {name} twice. Watch!", `name` being the companion's. The diver then double-taps
    /// it.
    case doubleTapDemo(name: String)
    /// The long press's demo, on a later day than the last demo, to the reader: "Psst! Hold your
    /// finger on {name} for bubbles. Watch!", `name` being the companion's. The diver then
    /// presses and holds it.
    case longPressDemo(name: String)
    /// The same for a companion that inks rather than bubbles (the giant squid): "Psst! Hold your
    /// finger on {name} for ink. Watch!"
    case longPressInkDemo(name: String)
    /// The onboarding tour's step after the voice offer, to the reader: "One more trick! Tap the
    /// camera to keep a memory of today. Watch!" The diver then taps the tank's camera button,
    /// jumps into a pretend memory card and has its picture taken.
    case memoryDemo
    /// The creature-tap demo's closing line, said from the perch once the diver is home from the
    /// pretend memory card: "You’ll find all your memories in the Gallery."
    case memoryGalleryTip
    /// After the onboarding tour, to a reader with the weather sky off: "Want the real weather in
    /// the sky? I can switch it on." The tank draws two buttons under it.
    case weatherOffer
    /// The reader turned the weather on from the offer, location allowed: "Weather on! You can
    /// switch it off any time in Settings."
    case weatherTurnedOn
    /// The reader said "Not now" to the weather offer: "No problem! You can switch the weather on
    /// any time in Settings."
    case weatherDeclined
    /// The reader turned the weather on from the offer but location is not allowed, so the sky
    /// stays off: "I need your location for that. You can allow it in Settings."
    case weatherNeedsLocation
    /// After the onboarding tour, to a reader with no walk reminder on: "Want a nudge to go for a
    /// walk? You can set walk reminders in Settings."
    case remindersTip
    /// The tank visit's daily announcement, said before its hello, to the reader: "Day {day}
    /// with {name}! Stage: {stage}.", `name` being the companion's and `stage` the display name of
    /// the growth stage it is drawn at, already localized. The tank shows neither anywhere else.
    case dayAndStage(day: Int, name: String, stage: String)
    /// Said on the completed tank after its congratulation, to the reader: how long the tank took
    /// and how far they walked for it. "Days together: {days}. Steps walked: {steps}." The
    /// completed screen shows neither anywhere else. Labels rather than a sentence, so no
    /// language has to agree a word with either count.
    case completionStats(days: Int, steps: Int)
    /// On a second tank's completed screen, after its numbers: the offer to share the moment, with
    /// "Share" and "Not now" under it. "What a proud moment! Want to share it?" The screen draws
    /// no Share button of its own on a second tank, so this is the way to it there.
    case shareOffer
    /// The share offer's "Share" tapped, the share sheet coming up: "{name} is in your Gallery
    /// too, ready to share again any time."
    case shareTaken(name: String)
    /// The share offer's "Not now": "No problem! {name} is in your Gallery, ready to share any
    /// time."
    case shareDeclined(name: String)
    /// The last of a first or second tank's completed visit, after the numbers (a first tank) or
    /// the share offer's answer (a second): the reader is pointed at the next tank, and "Start a
    /// new tank" comes in under the buddy once it has been said.
    /// "Ready for the next one? Tap Start a new tank to meet a new companion!"
    case startNewTankNudge
    /// The buddy asking for an App Store rating, "Rate Pixfin" under it (no "Not now": it stays
    /// until the button is tapped): on the fourth tap in a row on a first tank past 15,000 steps,
    /// or else on that tank's completed screen. Asked once. "Enjoying our dives together? A quick
    /// rating would mean the world to me!"
    case reviewOffer
    /// "Rate Pixfin" tapped, Apple's rating dialog asked for (which may or may not show): "Thank
    /// you so much! That means a lot to me."
    case reviewThanks
    /// The paywall's prices, first, to a reader who has finished a tank: the creature they raised
    /// last, swimming beside the buddy at its last stage. "Look how far we came! {name} grew all
    /// the way up.", `name` being that creature's. The buddy says it rather than the creature: the
    /// reader knows the buddy from the tank, and the creature is the one they grew.
    case paywallGrewUp(name: String)
    /// The paywall's prices, after the finished tank's numbers (`completionStats`), when that tank
    /// kept any memories: "Memories we kept: {count}, safe in your **Gallery**." A label rather
    /// than a sentence, so no word agrees with the count.
    case paywallMemories(count: Int)
    /// The paywall's prices, after the finished tank's numbers (`completionStats`): how much of
    /// the catalog the reader's Gallery holds. "Your **Gallery** keeps growing! Species found:
    /// {found} of {total}." Labels rather than a sentence, so no word agrees with either count.
    case paywallGallery(found: Int, total: Int)
    /// The paywall's prices, after the finished tank's numbers (`completionStats`) and in place of
    /// `paywallGallery`, when the reader walked more while raising that creature than before they
    /// met the buddy: "Before we met: {before} steps a day. With {name}: {during}. That’s {gain}
    /// more walking!" `before` and `during` are steps a day, `name` the finished creature's, and
    /// `gain` how much more `during` is than `before`, as a fraction (0.69 for 69%). Labels rather
    /// than a sentence, so no word agrees with a number or the name. Only ever a rise: a drop is
    /// never said (the paywall keeps the Gallery line instead).
    case paywallWalkingChange(before: Int, during: Int, name: String, gain: Decimal)
    /// The paywall's prices, last, as the creature chosen and named for the next tank swims in at
    /// its first stage: "Next up: {name}! Let’s keep walking together.", `name` being the new
    /// creature's. It stays up beside the plans.
    case paywallNextUp(name: String)
    /// The paywall's prices, in `paywallNextUp`'s place once that creature has swum off ahead and
    /// the buddy beckons after it from the screen's edge: "Come on! {name} is waiting for us."
    /// It stays up beside the plans.
    case paywallComeOn(name: String)
    /// The paywall's gift, put up after a cancel at Apple's payment sheet: "Wait! I have a
    /// **special offer** just for you. Open your **gift**!" It names no price or saving, which is
    /// the offer's to say once the gift is opened.
    case giftOffer
    /// The paywall's special offer, opened from the gift: how good the deal is and who it is for.
    /// "My best deal ever: {80%} off! Let’s keep the journey going with {name}.", `discount` the
    /// offer's own saving (formatted as a percentage in the line's language) and `name` the
    /// creature chosen for the next tank, or "… going together." with nobody chosen (a launch
    /// gate or Home Screen gift with no tank kept).
    case specialOfferDeal(discount: Decimal, name: String?)
    /// Said after the hello's line, to the reader: what keeping up today's walk buys the
    /// companion. "Keep it up and {name} reaches the next stage {day}.", or "… finishes growing
    /// {day}." where the next stage is its last, `name` being the companion's. Only ever the
    /// next stage, and only as far as the arithmetic honestly goes (a week at most).
    case walkProjection(name: String, growsUp: Bool, day: WalkProjectionDay)
    /// A line from the tank visits' pool, as `DiverLinePicker` picks it.
    case pooled(DiverPooledLine)

    /// The line in `locale`, its hero in the accent.
    public func text(locale: Locale) -> AttributedString {
        switch self {
        case .greeting:
            Self.localized("Hi! I’m **Pixfin**, your diving buddy.", locale: locale)
        case let .growTogether(name):
            Self.localized("Let’s grow \(Self.highlight(name)) together. I’ll be here for every milestone.", locale: locale)
        case let .stepsAccessNeeded(name):
            Self.localized(
                "Hi! Your steps aren’t reaching \(Self.highlight(name)) yet. The note below shows how to fix that.",
                locale: locale
            )
        case let .commitReady(name):
            Self.localized("Ready to walk with \(Self.highlight(name))? Hold the button and watch!", locale: locale)
        case let .commitHolding(name):
            Self.localized("Keep holding! \(Self.highlight(name)) is warming up.", locale: locale)
        case let .commitHalfway(name):
            Self.localized("Look at \(Self.highlight(name)) go! Don’t let go.", locale: locale)
        case .commitAlmost:
            Self.localized("Almost there! Hold on tight!", locale: locale)
        case let .commitLetGo(name):
            Self.localized("Hold again! \(Self.highlight(name)) was just getting started.", locale: locale)
        case let .commitDone(name):
            Self.localized("\(Self.highlight(name)) loves walking with you! Your first walk starts today.", locale: locale)
        case let .widgetSuggestion(name):
            Self.localized(
                "You wanted \(Self.highlight(name)) outside the app too. Want me to show you how?",
                locale: locale
            )
        case .widgetSuggestionDeclined:
            Self.localized("No problem! The **how-to** is in **Settings** whenever you want it.", locale: locale)
        case .tapTip:
            Self.localized("Psst! **Tap me** any time and I’ll tell you more.", locale: locale)
        case .voiceOffer:
            Self.localized("Want to hear my **voice**? I can read my lines aloud.", locale: locale)
        case .voiceTurnedOn:
            Self.localized("**Voice** on! You can switch it off any time in **Settings**.", locale: locale)
        case .voiceDeclined:
            Self.localized("No problem! You can turn my **voice** on any time in **Settings**.", locale: locale)
        case .soundOffer:
            Self.localized("Want to hear the water? I can turn the **sound** on.", locale: locale)
        case .soundTurnedOn:
            Self.localized("**Sound** on! You can switch it off any time in **Settings**.", locale: locale)
        case .soundDeclined:
            Self.localized("No problem! You can turn the **sound** on any time in **Settings**.", locale: locale)
        case let .creatureTapDemo(name):
            Self.localized("One more trick! Tap \(Self.highlight(name)) **once** to open the **details**. Watch!", locale: locale)
        case let .doubleTapDemo(name):
            Self.localized("Want to see a **trick**? Tap \(Self.highlight(name)) **twice**. Watch!", locale: locale)
        case let .longPressDemo(name):
            Self.localized("Psst! **Hold** your finger on \(Self.highlight(name)) for **bubbles**. Watch!", locale: locale)
        case let .longPressInkDemo(name):
            Self.localized("Psst! **Hold** your finger on \(Self.highlight(name)) for **ink**. Watch!", locale: locale)
        case .memoryDemo:
            Self.localized("One more trick! Tap the **camera** to keep a **memory** of today. Watch!", locale: locale)
        case .memoryGalleryTip:
            Self.localized("You’ll find all your **memories** in the **Gallery**.", locale: locale)
        case .weatherOffer:
            Self.localized("Want the real **weather** in the sky? I can switch it on.", locale: locale)
        case .weatherTurnedOn:
            Self.localized("**Weather** on! You can switch it off any time in **Settings**.", locale: locale)
        case .weatherDeclined:
            Self.localized("No problem! You can switch the **weather** on any time in **Settings**.", locale: locale)
        case .weatherNeedsLocation:
            Self.localized("I need your **location** for that. You can allow it in **Settings**.", locale: locale)
        case .remindersTip:
            Self.localized("Want a nudge to go for a walk? You can set **walk reminders** in **Settings**.", locale: locale)
        case let .dayAndStage(day, name, stage):
            Self.localized(
                "Day \(day) with \(Self.highlight(name))! Stage: \(Self.highlight(stage)).",
                locale: locale
            )
        case let .completionStats(days, steps):
            Self.localized(
                "Days together: \(Self.highlight(days.formatted(.number.locale(locale)))). Steps walked: \(Self.highlight(steps.formatted(.number.locale(locale)))).",
                locale: locale
            )
        case .shareOffer:
            Self.localized("What a proud moment! Want to **share** it?", locale: locale)
        case let .shareTaken(name):
            Self.localized(
                "\(Self.highlight(name)) is in your **Gallery** too, ready to **share** again any time.",
                locale: locale
            )
        case let .shareDeclined(name):
            Self.localized(
                "No problem! \(Self.highlight(name)) is in your **Gallery**, ready to **share** any time.",
                locale: locale
            )
        case .reviewOffer:
            Self.localized("Enjoying our dives together? A quick **rating** would mean the world to me!", locale: locale)
        case .reviewThanks:
            Self.localized("Thank you so much! That means a lot to me.", locale: locale)
        case let .paywallGrewUp(name):
            Self.localized("Look how far we came! \(Self.highlight(name)) grew all the way up.", locale: locale)
        case let .paywallMemories(count):
            Self.localized(
                "Memories we kept: \(Self.highlight(count.formatted(.number.locale(locale)))), safe in your **Gallery**.",
                locale: locale
            )
        case let .paywallGallery(found, total):
            Self.localized(
                "Your **Gallery** keeps growing! Species found: \(Self.highlight(found.formatted(.number.locale(locale)))) of \(Self.highlight(total.formatted(.number.locale(locale)))).",
                locale: locale
            )
        case let .paywallWalkingChange(before, during, name, gain):
            Self.localized(
                "Before we met: \(Self.highlight(before.formatted(.number.locale(locale)))) steps a day. With \(Self.highlight(name)): \(Self.highlight(during.formatted(.number.locale(locale)))). That’s \(Self.highlight(Self.percent(gain, locale: locale))) more walking!",
                locale: locale
            )
        case let .paywallNextUp(name):
            Self.localized("Next up: \(Self.highlight(name))! Let’s keep walking together.", locale: locale)
        case let .paywallComeOn(name):
            Self.localized("Come on! \(Self.highlight(name)) is waiting for us.", locale: locale)
        case .giftOffer:
            Self.localized("Wait! I have a **special offer** just for you. Open your **gift**!", locale: locale)
        case let .specialOfferDeal(discount, name):
            if let name {
                Self.localized(
                    "My best deal ever: \(Self.highlight(Self.percent(discount, locale: locale))) off! Let’s keep the journey going with \(Self.highlight(name)).",
                    locale: locale
                )
            } else {
                Self.localized(
                    "My best deal ever: \(Self.highlight(Self.percent(discount, locale: locale))) off! Let’s keep the journey going together.",
                    locale: locale
                )
            }
        case .startNewTankNudge:
            Self.localized("Ready for the next one? Tap **Start a new tank** to meet a new companion!", locale: locale)
        case let .walkProjection(name, growsUp, day):
            growsUp
                ? Self.localized(
                    "Keep it up and \(Self.highlight(name)) finishes growing \(Self.phrase(day, locale: locale)).",
                    locale: locale
                )
                : Self.localized(
                    "Keep it up and \(Self.highlight(name)) reaches the next stage \(Self.phrase(day, locale: locale)).",
                    locale: locale
                )
        case let .pooled(line):
            line.text(locale: locale)
        }
    }

    /// `value` as a whole percentage in `locale`: 0.8 as "80%", "80 %" in German and French.
    static func percent(_ value: Decimal, locale: Locale) -> String {
        value.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    /// "today", "tomorrow" or "by Thursday", in `locale`. Each is a whole phrase in the catalog,
    /// its preposition included, because languages disagree about which of the three takes one.
    static func phrase(_ day: WalkProjectionDay, locale: Locale) -> String {
        let value: String.LocalizationValue = switch day {
        case .today: "Diver.Projection.Today"
        case .tomorrow: "Diver.Projection.Tomorrow"
        case let .by(date): "Diver.Projection.By \(date.formatted(.dateTime.weekday(.wide).locale(locale)))"
        }
        return String(localized: LocalizedStringResource(value, locale: locale, bundle: .atURL(Bundle.module.bundleURL)))
    }

    /// `value` from the Diver catalog in `locale`, the lookup `Text` makes. The words a line's
    /// text marks `**like this**` are its key words - what it is about and where to find it,
    /// such as "weather" and "Settings" - drawn in the accent like the companion's name. The
    /// catalog marks the same words in every language, so each translation picks out its own.
    static func localized(_ value: String.LocalizationValue, locale: Locale) -> AttributedString {
        var text = AttributedString(localized: LocalizedStringResource(
            value,
            locale: locale,
            bundle: .atURL(Bundle.module.bundleURL)
        ))
        let marked = text.runs
            .filter { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }
            .map(\.range)
        for range in marked {
            // Accent rather than bold: the line is already heavy, and the accent is what the
            // reveal reads as a hero word.
            text[range].inlinePresentationIntent = nil
            text[range].swiftUI.foregroundColor = Color.accentColor
        }
        return text
    }

    /// `value` as the line's hero: the accent colour, which the reveal reads as a hero word.
    static func highlight(_ value: String) -> AttributedString {
        var highlighted = AttributedString(value)
        highlighted.swiftUI.foregroundColor = Color.accentColor
        return highlighted
    }
}
