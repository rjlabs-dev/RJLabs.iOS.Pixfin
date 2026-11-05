import Models

/// Stable accessibility identifiers consumed by the XCUITest e2e suite in `PixfinUITests/`.
///
/// This registry mirrors the central analytics-id pattern: identifiers live in one place,
/// namespaced per feature, rather than being declared ad-hoc inside feature targets. The
/// tests link `SharedUI` and reference these constants directly, so a renamed value is a
/// build error rather than a silent mismatch. The raw string *values* are still the
/// on-screen contract — freeze a shipped value the same way as analytics ids and `Species.id`.
///
/// Identifiers are invisible to users and to snapshot tests — an `accessibilityIdentifier`
/// changes nothing visual; it only surfaces to the accessibility / automation layer.
/// Apply them in views via `.accessibilityIdentifier(_:)` on the target control.
public enum AccessibilityID {

    /// Shared controls that belong to no one feature, because they are rendered by a
    /// `SharedUI` component several features mount.
    public enum Common {
        /// The "12/32" counter under a length-bounded text field (`CharacterCountLabel`).
        /// The new-tank naming step and the rename field show one under this id, so a suite
        /// asserting on it must scope to the screen it is on rather than assuming a single
        /// match app-wide. The onboarding tour's naming page names its own
        /// (`Onboarding.namingCounter`).
        public static let characterCount = "common.character-count"
    }

    /// The root `TabView` tab items (`AppFeature`). Tagged on each `.tabItem` label so a suite
    /// can switch tabs type-safely instead of matching the localized tab title. Queried with a
    /// type-agnostic descendants lookup (`tapAny`) since SwiftUI surfaces a `.tabItem`'s id on
    /// the tab-bar button on some OS versions and on its inner label on others.
    public enum Tab {
        public static let tank = "tab.tank"
        public static let progress = "tab.progress"
        public static let gallery = "tab.gallery"
        public static let settings = "tab.settings"
    }

    /// `HealthAccessGuideSheet` - how to turn on Steps for Pixfin in iOS Settings, presented
    /// by every Open Health prompt: onboarding's, the tank's and the Progress tab's.
    public enum HealthAccessGuide {
        public static let root = "health-access-guide"
        public static let goToSettings = "health-access-guide.go-to-settings"
        public static let close = "health-access-guide.close"
    }

    /// `OnboardingFeature` - the first-run tour: one page at a time inside the tour's
    /// shell, which draws a back arrow and a progress bar above the page and a pinned
    /// bar of controls below it.
    public enum Onboarding {
        /// The shell's container; assert visible to confirm onboarding is showing.
        public static let root = "onboarding"

        /// The shell's back arrow, on the pages that draw one.
        public static let back = "onboarding.back"
        /// The shell's Continue on a question page and on the companion and naming pages,
        /// disabled until the page has an answer, and the meet page's Let's go and the
        /// how-it-helps and different pages' Continue, which have no answer to wait for, and the
        /// commit page's Let's go, drawn once its hold is complete. Every page built for the
        /// question tour takes it, whatever its button says; the pages the tour had before its
        /// questions keep their own ids below.
        public static let continueButton = "onboarding.continue"
        public static let companionShare = "onboarding.companion-share.share"
        public static let companionSharePreview = "onboarding.companion-share.preview"
        /// The shell's progress bar, which reads "Step 2 of 4".
        public static let progress = "onboarding.progress"
        /// The companion's disc at the end of the shell's top band, on the question pages once a
        /// companion is kept, and on no other page. Not a control, and hidden while VoiceOver runs,
        /// but left in the tree otherwise, with no label, so a UI test can check which pages draw
        /// it. Type-agnostic: it is one element, and not a button or an image.
        public static let companionBadge = "onboarding.companion-badge"

        /// The root of one page, by its kebab-case name (`health-kit`). The shell puts it
        /// on every page, so a page does not put it on itself.
        public static func page(_ page: String) -> String {
            "onboarding.\(page)"
        }

        /// One option row on a question page, by the page's and the option's kebab-case
        /// names (`onboarding.activity.option.on-feet`).
        public static func option(page: String, option: String) -> String {
            "onboarding.\(page).option.\(option)"
        }

        /// One card on the how-it-helps page, by the kebab-case id of the obstacle it answers
        /// (`onboarding.how-it-helps.card.forget`). A card is one element, its line and its
        /// sentence read together, and not a button, so a UI test finds it type-agnostically.
        public static func howItHelpsCard(_ obstacle: String) -> String {
            "onboarding.how-it-helps.card.\(obstacle)"
        }

        /// The different page's two cards: what most step apps do, and what Pixfin does
        /// instead, with a line on each for the same reasons. A card is one element, its title
        /// and its lines read together, and not a button, so a UI test finds it
        /// type-agnostically.
        public static let differentMostApps = "onboarding.different.most-apps"
        public static let differentPixfin = "onboarding.different.pixfin"

        #if DEBUG
        /// One line on a different-page card, by the card's id and the kebab-case id of the
        /// reason it answers (`onboarding.different.pixfin.streak`), and the card's title
        /// (`onboarding.different.pixfin.title`): invisible elements over their frames, there
        /// only while the 05_NoStreaks screenshot is captured (`screenshotNoStreaks`). A card is
        /// one element to VoiceOver otherwise, so nothing inside it has a frame of its own for the
        /// capture to record a line's place from.
        public static func differentLine(card: String, reason: String) -> String {
            "\(card).\(reason)"
        }
        public static func differentTitle(card: String) -> String {
            "\(card).title"
        }
        #endif

        /// The first page's forward CTA, "Get started". A distinct id from when a paged
        /// `TabView` kept off-screen pages in the hierarchy, where a shared id was ambiguous;
        /// the shell shows one page at a time now, and shipped ids stay frozen - it keeps
        /// `next` although its button reads "Get started". `onboarding.depth.next` went with
        /// the third pitch screen and `onboarding.surface.next` with the widget page, which
        /// the placement page replaced, and neither is reused.
        public static let conceptNext = "onboarding.concept.next"

        /// "Welcome back. Skip ahead" under Get started once StoreKit confirms premium.
        /// Omitted from the Settings replay.
        public static let conceptSkipAhead = "onboarding.concept.skip-ahead"
        /// The first page's words under its phone: the slide's label and headline, one element
        /// that VoiceOver adjusts to turn the phone a slide either way.
        public static let conceptSlides = "onboarding.concept.slides"

        /// The companion page's carousel of every creature. A tap on a tank chooses its
        /// creature, and the shell's Continue stays disabled until one is chosen; to
        /// VoiceOver it is one adjustable element - swipe up or down to move through the
        /// creatures, double-tap to choose. A UI test that taps it chooses whatever tank
        /// is under the tap at that moment, since the row drifts, and a tap that lands in
        /// the water between two tanks chooses nothing but stops the row for good.
        public static let companionCarousel = "onboarding.companion.carousel"

        /// The naming page's name field, which opens empty with the chosen creature's
        /// suggested name as its placeholder, and the "12/32" counter under it. The page's
        /// Continue is the shell's (`continueButton`), disabled while the name is blank.
        public static let namingField = "onboarding.naming.field"
        public static let namingCounter = "onboarding.naming.counter"

        /// The meet page's steps bar, which the reader drags to grow the companion above it.
        /// One adjustable element - the bar, its thumb and the line under it together - whose
        /// value names the stage the fill has reached and the steps at it; VoiceOver swipes up
        /// and down a stage at a time. A UI test drags along it with
        /// `press(forDuration:thenDragTo:)`: a touch anywhere on it puts the fill under the
        /// finger. Drawn only with a creature, so not at accessibility text sizes.
        public static let meetGrowthBar = "onboarding.meet.growth-bar"

        /// HealthKit permission screen. `healthKitContinue` is the forward button shown
        /// instead of Connect when Health access is already granted (a replayed tour);
        /// `healthKitOpenHealth` replaces Connect when access was already decided and the
        /// system sheet won't reappear (routes to the Health app).
        public static let healthKitConnect = "onboarding.health-kit.connect"
        public static let healthKitSkip = "onboarding.health-kit.skip"
        public static let healthKitContinue = "onboarding.health-kit.continue"
        public static let healthKitOpenHealth = "onboarding.health-kit.open-health"

        /// The walk-time page's time picker, drawn in the chosen row's caption place once a row
        /// with a time is chosen, and on no other row. A compact date picker: XCUITest finds it
        /// among `datePickers`. The page's rows are `option(page: "walk-time", option:)`, and its
        /// Continue is the shell's (`continueButton`).
        public static let walkTimePicker = "onboarding.walk-time.picker"

        /// The weather page's pair once iOS has declined location - before the page, or in its
        /// prompt - and will not show its prompt again: Open Settings, to Pixfin's page in iOS
        /// Settings, and Not now beside it, which leads on. Otherwise the page's one control is
        /// the shell's Continue (`continueButton`), which presents the system location prompt,
        /// or moves on when location is already allowed.
        public static let weatherOpenSettings = "onboarding.weather.open-settings"
        public static let weatherNotNow = "onboarding.weather.not-now"

        /// The reminders page's pair when notifications were declined before it, and iOS will
        /// not show its prompt again: Open Settings, to Pixfin's notification settings, and Not
        /// now beside it. Both lead on. Otherwise the page's one control is the shell's Continue
        /// (`continueButton`), which presents Apple's prompt, or sets the reminder at once when
        /// notifications are already allowed.
        public static let remindersOpenSettings = "onboarding.reminders.open-settings"
        public static let remindersNotNow = "onboarding.reminders.not-now"

        /// One row on the building page's checklist, by its name (`onboarding.building.row.health`).
        /// A row is one element, its words and whether it is done read together, and not a button,
        /// so a UI test finds it type-agnostically. Only the rows this reader's loader ticks are
        /// there: the Health row with steps readable, and the reminder row after the reminders
        /// page set one. The page has no control: it moves on to the plan page by itself.
        public static func buildingRow(_ row: String) -> String {
            "onboarding.building.row.\(row)"
        }

        /// The plan page, which was the pace page earlier in 3.0.0: its root is
        /// `onboarding.plan`, and **its controls keep the pace page's ids**, since shipped ids
        /// stay frozen.
        ///
        /// `planAverage` is the line under the plan quoting the reader's usual steps, present
        /// only when a week of steps came back - its value says average, which is what that page
        /// showed before it led with a plan. `planContinue` leads on from the page when it has a
        /// plan and Health can see steps - to the commit page (`page("commit")`), or out of the
        /// Settings replay; its value still says done, the pace
        /// page's button. `planOpenHealth` / `planNotNow` are the pair offered when no steps came
        /// back.
        public static let planAverage = "onboarding.pace.average"
        public static let planContinue = "onboarding.pace.done"
        public static let planOpenHealth = "onboarding.pace.open-health"
        public static let planNotNow = "onboarding.pace.not-now"

        /// The plan page's picture of where the plan goes: the line of the daily goal rising toward
        /// 8,000 a day, one element read as the words under it - or, for a plan already there, its
        /// scale against the target, one element read as its two labels.
        public static let planChart = "onboarding.plan.chart"
        /// The plan page's card for the companion: how soon it grows up, and on a first run the
        /// first three creatures. One element, its lines read together, and the name among them.
        public static let planCompanion = "onboarding.plan.companion"
        /// The plan page's reminder row, "A nudge at 12:30", on the answers card when the
        /// reminders page set a reminder in this run of the tour, and on no other.
        public static let planReminder = "onboarding.plan.reminder"
        /// "How we set it", the plan page's disclosure. The system's own, whose group hands the
        /// id to the row that opens it and to the words it shows, so a UI test taps the first
        /// match.
        public static let planHowWeSetIt = "onboarding.plan.how-we-set-it"

        /// The commit page's hold button: held down, its ring fills and the companion does a trick
        /// at every fifth of it, and let go the ring runs back, and once the hold is complete the
        /// shell's Let's go (`continueButton`) takes its place. One element with the button trait,
        /// whose default action completes the hold at once, which is what VoiceOver, Switch
        /// Control, Voice Control and a keyboard use. A UI test holds it with
        /// `press(forDuration:)` for at least seven seconds: a tap is a press let go at once, and
        /// completes nothing.
        public static let commitHold = "onboarding.commit.hold"

        /// Close button — present only when the tour is replayed from Settings; first-launch
        /// onboarding gates app entry and shows no close.
        public static let close = "onboarding.close"
    }

    /// `ThemePicker` target — the new-tank flow: theme → journey → species → naming.
    /// Cell selectors are functions (the journey/species lists are catalog-driven, so
    /// they're keyed by the item's stable `.id`); the fixed themes map centrally here.
    public enum CreateTank {
        /// Root anchor for the theme step - assert visible to confirm the flow's
        /// first screen is showing.
        ///
        /// It replaced `create-tank.entry`, the empty state's "Create your first
        /// tank" CTA, when the Tank tab with no tank became the theme step
        /// itself: there is no longer a button between the tab and the flow, so
        /// "the app is reachable and there is no tank" is asserted by this
        /// screen being up rather than by a CTA offering to open it.
        ///
        /// Anchored on the step's `ScrollView` per the codebase's root-anchor
        /// rule - an identifier on a bare stack propagates down and overrides
        /// every descendant's, which would rewrite the theme cells' own ids.
        public static let themeRoot = "create-tank.theme.root"

        public static func theme(_ theme: SpeciesTheme) -> String {
            switch theme {
            case .freshwater:   "create-tank.theme.freshwater"
            case .tropicalReef: "create-tank.theme.tropical-reef"
            case .deepSea:      "create-tank.theme.deep-sea"
            case .satoyama:     "create-tank.theme.satoyama"
            case .amazon:       "create-tank.theme.amazon"
            }
        }
        public static let themeContinue = "create-tank.theme.continue"
        /// The line shown when Continue is tapped with no theme chosen. Absent
        /// until it is, so its presence *is* the assertion.
        public static let themeValidation = "create-tank.theme.validation"

        public static func journey(_ id: String) -> String { "create-tank.journey.\(id)" }
        public static let journeyContinue = "create-tank.journey.continue"
        /// The line shown when Continue is tapped with no scene chosen.
        public static let journeyValidation = "create-tank.journey.validation"

        public static func species(_ id: String) -> String { "create-tank.species.\(id)" }
        public static let speciesContinue = "create-tank.species.continue"
        /// The line shown when Continue is tapped with no creature chosen.
        public static let speciesValidation = "create-tank.species.validation"

        /// The naming step's name field, which opens empty with the creature's suggested
        /// name as its placeholder.
        public static let nameField = "create-tank.name.field"
        public static let nameConfirm = "create-tank.name.confirm"
        /// The line shown when Start tank is refused for a blank name - tapped, or reached
        /// through the colour-morph sheet's Raise this one.
        public static let nameValidation = "create-tank.name.validation"
        /// The colour-morph sheet row on the naming step. Absent when the
        /// species has no morph, or its art has not shipped.
        public static let morphRow = "create-tank.morph.row"
    }

    /// `Morph` target - the colour-morph sheet.
    public enum Morph {
        /// Root anchor: assert visible to confirm the sheet is presented.
        public static let root = "morph"
        /// Confirm the entry under the cursor. Was `morph.buy` while a
        /// morph could be charged for.
        public static let apply = "morph.apply"
        /// Dismiss without choosing, keeping the creature as it is.
        public static let keepCanonical = "morph.keep-canonical"
        /// One entry in the selector strip, by morph id. `nil` is the species'
        /// own colouring - the way back off a morph, which the strip carries
        /// wherever a creature already exists, so its presence is itself the
        /// assertion that the revert is reachable.
        public static func option(_ variantID: String?) -> String {
            "morph.option.\(variantID ?? "canonical")"
        }
    }

    /// `Paywall` target — the premium subscription sheet.
    public enum Paywall {
        /// The primary purchase CTA (subscribes to the selected plan).
        public static let subscribe = "paywall.subscribe"
        /// The special offer, over the whole paywall after every cancel at Apple's payment
        /// sheet: the yearly plan at its discounted price. Assert visible to confirm the offer
        /// went up. On its scroll view, which holds its own id, so the controls inside keep
        /// theirs.
        public static let specialOffer = "paywall.special-offer"
        /// The offer's dark card, "80% off": one element whose label is its line.
        public static let specialOfferDiscount = "paywall.special-offer.discount"
        /// Twelve months of the monthly plan struck beside the offer's own price a year.
        public static let specialOfferPrice = "paywall.special-offer.price"
        /// "80% less than monthly rate!" under the offer's price.
        public static let specialOfferSaving = "paywall.special-offer.saving"
        /// The offer's one button - buys the discounted yearly plan through Apple's sheet.
        public static let specialOfferClaim = "paywall.special-offer.claim"
        /// The offer's terms under its button: the free days and the year's price, or how it
        /// renews where the Apple ID has had a free trial already.
        public static let specialOfferTerms = "paywall.special-offer.terms"
        /// The offer's links to the Terms and the Privacy Policy, under its terms - pushed on
        /// the offer's own navigation stack.
        public static let specialOfferTermsLink = "paywall.special-offer.terms-link"
        public static let specialOfferPrivacyLink = "paywall.special-offer.privacy-link"
        /// The offer's Restore link, beside Terms and Privacy under its terms.
        public static let specialOfferRestore = "paywall.special-offer.restore"
        /// "🐠 Cancel anytime" over the offer's button.
        public static let specialOfferCancelAnytime = "paywall.special-offer.cancel-anytime"
        /// The close button at the offer's top trailing corner, back to the prices.
        public static let specialOfferClose = "paywall.special-offer.close"
        /// The gift, "We have a gift for you", over the whole paywall after every cancel at
        /// Apple's payment sheet, in front of the special offer.
        public static let gift = "paywall.gift"
        /// The gift's "Open my gift": the special offer rises over it.
        public static let giftOpen = "paywall.gift.open"
        /// The close button at the gift's top trailing corner, back to the prices.
        public static let giftClose = "paywall.gift.close"
        /// Root anchor of the paywall - the container its pages are drawn in one at a time, on
        /// the guided flow and on the standard sheet alike.
        public static let guided = "paywall.guided"
        /// The back arrow in the navigation bar, on the walk page when the new-tank gate's
        /// carousel came before it: to the page before. Never on the prices.
        public static let back = "paywall.back"
        /// Continue on the new-tank gate's carousel page, the one guided flow that opens on it.
        public static let guidedValueNext = "paywall.guided.value.next"
        /// The new-tank gate's carousel of creatures. A tap on a tank chooses its
        /// creature; to VoiceOver it is one adjustable element - swipe up or down to
        /// move through the creatures, double-tap to choose. A UI test that taps it
        /// chooses whatever tank is under the middle of the row at that moment, since
        /// the row drifts.
        public static let carousel = "paywall.guided.value.carousel"
        /// "Have a code? Redeem it" under Continue on the new-tank gate's carousel page. Its
        /// own identifier rather than `redeemCode`'s, because while the flow moves from one
        /// page to the next both can be in the tree at once.
        public static let guidedRedeemCode = "paywall.guided.value.redeem-code"
        /// The walk page, "Walk with Pip and reach 8,000 steps a day": the reader's week
        /// beside their plan, before the prices. The guided flow's first page, and its second
        /// on the new-tank gate, after the carousel. On the page's scroll view, which holds
        /// everything but the pinned bar under it: Continue is not inside it. Not on a container around the page, which would merge into the guided flow's
        /// own container and never reach the tree under this id.
        public static let walk = "paywall.walk"
        /// The walk page's card: the reader's walking now beside where their plan takes it.
        /// One combined element whose label carries both columns' figures, so a test reads
        /// `.label` - and it says "Your week" only when Health gave a week to show.
        public static let walkComparison = "paywall.walk.comparison"
        /// The research line under the walk page's rows, the study the 8,000-step target
        /// comes from.
        public static let walkResearch = "paywall.walk.research"
        /// Continue on the walk page. It moves on to the prices and buys nothing.
        public static let walkContinue = "paywall.walk.continue"
        /// The showcase page, "Try Pixfin for free": the reader's companion growing in its
        /// tank, on the home-screen widget and on the wrist.
        public static let showcase = "paywall.showcase"
        /// The showcase's looping picture, one element to VoiceOver.
        public static let showcaseStage = "paywall.showcase.stage"
        /// "Try for $0.00" on the showcase page. It moves on to the prices and buys nothing.
        public static let showcaseContinue = "paywall.showcase.continue"
        /// The prices page - the park photograph, the headline, the two plan cards and the
        /// purchase button. On the page's own container, so its buttons keep
        /// their ids.
        public static let plans = "paywall.plans"
        /// The prices page's headline, "Choose your Pixfin Plan", the plan in the accent: the
        /// same for every reader. The app's name is in it in every language.
        public static let plansHeadline = "paywall.plans.headline"
        /// "MOST POPULAR" across the top of the yearly plan's card. Drawn over the card's
        /// button rather than inside it, so it is an element of its own.
        public static let plansBanner = "paywall.plans.banner"
        /// "🐠 No payments due now" over the purchase button while the yearly plan's free week
        /// can be started, "🐠 Cancel anytime" otherwise. The error and restore messages take
        /// its place when there is one.
        public static let cancelAnytime = "paywall.plans.cancel-anytime"
        /// "Restore" at the navigation bar's trailing end on the prices page. Assert it is
        /// hittable on arrival: a returning subscriber should not have to read a pitch to find
        /// the way out.
        public static let restore = "paywall.restore"
        /// "Redeem a code" in the prices page's small print, under its button and the terms -
        /// opens Apple's offer-code sheet. Presence
        /// only in UI tests: the sheet is Apple's and can't be driven deterministically on the
        /// simulator.
        public static let redeemCode = "paywall.redeem-code"
        /// The error text shown when a purchase / restore fails (paywall stays presented).
        public static let errorMessage = "paywall.error-message"
        /// Tap-to-retry control shown when the StoreKit price fetch fails.
        public static let retryPrices = "paywall.retry-prices"
        /// The small print's legal links, under the prices page's button - each pushes the shared `LegalDocumentView` (a WebView, anchored
        /// `Legal.root`) onto the paywall's own navigation stack.
        public static let terms = "paywall.terms"
        public static let privacy = "paywall.privacy"
        /// What the prices page's purchase button costs for the plan picked - "7 days free, then
        /// $44.99 a year. Cancel anytime." - under the button, over the small print.
        public static let renewalTerms = "paywall.renewal-terms"

        /// The selectable plan cards (yearly / monthly). Keyed by plan so a test can tap a
        /// specific card and assert its selection trait (`.isSelected`) plus the resulting
        /// Subscribe-CTA label change. Lifetime keeps its id although no card draws it any more:
        /// the plan still exists for the readers who bought it. The special offer's discounted
        /// yearly plan has one too, though the prices page draws no card for it either.
        public static func plan(_ plan: SubscriptionPlan) -> String {
            switch plan {
            case .monthly:        "paywall.plan.monthly"
            case .yearly:         "paywall.plan.yearly"
            case .lifetime:       "paywall.plan.lifetime"
            case .yearlyDiscount: "paywall.plan.yearly-discount"
            }
        }
    }

    /// `TankFeature` — the Home tab's active-tank layout (scene + bar + actions).
    /// With no tank the tab shows the new-tank flow's theme step instead, which
    /// is `CreateTank.themeRoot`; these cover the tank itself.
    public enum Tank {
        public static let weatherReadout = "tank.weather.readout"
        /// "Weather unavailable" in the readout's place after a failed fetch; a tap retries.
        public static let weatherUnavailable = "tank.weather.unavailable"
        public static let forecastSheet = "tank.weather.forecast"
        public static let forecastClose = "tank.weather.close"
        public static let weatherAttribution = "tank.weather.attribution"

        /// The active tank's day line ("Day 4 · Sub-adult"), which doubles as its root anchor:
        /// assert it visible to confirm a tank is shown.
        public static let root = "tank.active"
        /// The steps progress bar. A combined element whose label carries the "N / M"
        /// count, so a test reads `.label` to assert progress moved.
        public static let stepsBar = "tank.bar.steps"
        /// In-scene speaker toggle (ambient sound on/off).
        public static let soundToggle = "tank.sound-toggle"
        /// The resubscribe banner, drawn while a subscription that will not renew is still
        /// running: its words, combined into one element, so a test can assert it is shown.
        public static let resubscribeBanner = "tank.resubscribe-banner"
        /// The banner's Resubscribe button, which opens the special offer.
        public static let resubscribeBannerButton = "tank.resubscribe-banner.button"
        /// The morph button on the active tank's bottom row, above the steps bar -
        /// a clear-glass circle carrying the hero of the creature in the tank: the
        /// morph it is wearing, or the species' own colouring. Opens the same sheet
        /// the naming step's row does.
        public static let morphButton = "tank.morph-button"
        /// The connect-Health prompt shown under the steps bar when steps are
        /// unreadable. Opens the Health app.
        public static let connectHealth = "tank.connect-health"
        /// Today's walk, under the steps bar when steps are readable: today's steps against
        /// the day's goal and the time left, and what keeping it up buys the creature. A
        /// combined element whose label carries the numbers, so a test reads `.label`.
        public static let dailyWalk = "tank.daily-walk"
        /// The reminders quick-stat pill: a bell icon plus the count of enabled
        /// reminders, opening the walk-reminders sheet straight from the tank - its
        /// only entry point now. A combined a11y element, so query it with `tapAny`,
        /// not `tapButton`.
        public static let remindersPill = "tank.pill.reminders"
        /// The SpriteKit creature scene (an `.isImage` a11y element). A test presses it to
        /// long-press the creature (hit-test relaxed under the `creatureLongPressAnywhere` flag).
        public static let creatureScene = "tank.creature-scene"

        #if DEBUG
        /// The creature itself, where the scene draws it: an invisible element laid over the
        /// posed creature while a screenshot is captured (`screenshotPose`), and at no other
        /// time. SpriteKit draws the creature, and the accessibility tree cannot see into the
        /// scene, so this is how a capture learns the creature's frame on screen.
        public static let creature = "tank.creature"
        #endif
        /// The creature's name on the active tank's top row - a Button opening the same detail
        /// sheet the long-press does. Distinct from `creatureScene` so a test (and the
        /// analytics) can tell the two entry points apart, and because this one is the only
        /// route VoiceOver has: the scene above is an `.isImage` element with no action, so
        /// before this button existed the detail sheet was unreachable with VoiceOver on.
        public static let creatureName = "tank.creature-name"

        /// The completed-tank celebration scene (root anchor), its "Start a new tank" CTA, and the
        /// Share button (presents the system share sheet) — all shown once the steps bar fills and
        /// the tank archives.
        public static let completedRoot = "tank.completed"
        public static let startNewTank = "tank.start-new-tank"
        /// The finished tank's subtitle ("Your betta has fully matured.") and its stats (days to
        /// complete, total steps): with `completedRoot`, the header and the stats the App Store
        /// search asset's payoff card is cut from, by the regions the screenshot suite records.
        public static let completedSubtitle = "tank.completed-subtitle"
        public static let completedStats = "tank.completed-stats"
        public static let shareCompletion = "tank.share-completion"
        /// Share pill on the ACTIVE tank screen — shares the day-N progress
        /// card. Distinct from `shareCompletion` so a UI test can target the
        /// in-progress share without ambiguity.
        public static let shareProgress = "tank.share-progress"
    }

    /// `WalkRemindersFeature` — the reminders sheet opened from the tank's Reminders pill.
    ///
    /// The values said `water-reminders` until 2026-11-01, from when these were water
    /// reminders. Only the UI tests read them, through these constants, so the rename moved
    /// both sides at once.
    public enum WalkReminders {
        public static let root = "walk-reminders"
        /// Toolbar add (+) button.
        public static let add = "walk-reminders.add"
        /// Swipe-to-delete button on a reminder row.
        public static let deleteReminder = "walk-reminders.delete"
        /// Toolbar close button.
        public static let close = "walk-reminders.close"
        /// The auth card's "Allow notifications" CTA, shown while the permission has never
        /// been asked.
        public static let allowNotifications = "walk-reminders.allow-notifications"
        /// The auth card's "Open Settings" CTA, which replaces "Allow" once the permission
        /// has been declined and iOS will no longer prompt.
        public static let openSettings = "walk-reminders.open-settings"
    }

    /// `ProgressFeature` - the Progress tab: its root anchor, the share button in its
    /// navigation bar, and the cards a test reads. The tab item itself is `Tab.progress`.
    ///
    /// These were `stats.*` while the screen was a sheet behind a pill on the tank. New
    /// values rather than kept ones: nothing outside this project's UI tests reads them.
    public enum Progress {
        /// The scroll view holding the cards; assert it to confirm the tab is showing.
        public static let root = "progress"
        /// Goals met's heading, at the top of the card stack: the count ("12 goals met"), or
        /// before the first one what earns it. On the heading rather than the card, and only
        /// once the card draws the reader's goals: absent while it waits or shows the Connect
        /// prompt. Worth an id despite being non-interactive, for the reason the days-active
        /// figure it replaced had one: a count only exists once something draws it, and what a
        /// test needs to assert is that the tab states it.
        public static let goalsMet = "progress.goals-met"
        /// The Goals met card itself, the container its heading, line and week sit in: where the
        /// card is on screen, which the App Store capture records to lift the card out of the tab.
        /// On a container of its own, so it stays on the card rather than replacing the heading's.
        public static let goalsMetCard = "progress.goals-met.card"
        /// Your plan's headline figure, today's goal ("5,300 steps a day"). On the figure rather
        /// than the card, which holds two controls of its own: an id on the card would land on
        /// them. Assert it carries a digit to confirm the card states a plan.
        public static let plan = "progress.plan"
        /// Your plan's pill: today's walk, "about 25 min left" or "Goal met".
        public static let planToday = "progress.plan.today"
        /// Your plan's "How we set it". The system's disclosure, whose group hands the id to the
        /// row that opens it and to the words it shows.
        public static let planHowWeSetIt = "progress.plan.how-we-set-it"
        /// Plan progress, one element to VoiceOver (its title, the percentage and the plan's
        /// sentence) once it draws the plan; absent while it waits or shows the Connect prompt.
        public static let planProgress = "progress.plan-progress"
        /// Your companion's heading: the running tank's creature's name, over its species, today's
        /// stage and the ladder of stages it has reached. On the name, whose label a test reads,
        /// rather than the card. Absent with no tank, when the card is not drawn at all. Assert its
        /// label names the creature to confirm the card describes the tank that is running.
        public static let companion = "progress.companion"
        /// The Your companion card itself, the container its heading, ladder and stages sit in:
        /// where the card is on screen, which the App Store capture records to lift the card out
        /// of the tab. Set after the card becomes a container, so it stays on the card and the
        /// heading and the stage elements keep their own.
        public static let companionCard = "progress.companion.card"
        /// Your steps' headline: the week's average a day ("5,300 steps a day on average"), or
        /// today's steps so far on the week's first day. On the headline rather than the card,
        /// which holds the week's menu. Absent while the card waits or shows the Connect prompt.
        /// Assert it carries a digit to confirm the card states the week.
        public static let steps = "progress.steps"
        /// Your steps' week menu: this week, last week, and two and three weeks ago.
        public static let stepsWeekPicker = "progress.steps.week-picker"
        /// Changes' title, over a row for each period whose walking it can compare. The card is
        /// not drawn at all when there is no row, so assert this to confirm there is at least one.
        public static let changes = "progress.changes"
        /// Activity level's headline: where the reader's plan takes them on the scale of steps a
        /// day ("Your plan takes you to moderate activity"). On the headline rather than the card,
        /// which holds the info button. The card is not drawn at all until three of the last thirty
        /// days carry steps, so assert this to confirm it is.
        public static let activityLevel = "progress.activity-level"
        /// Activity level's info button, which opens the sheet of bands, their ranges and the
        /// paper they come from.
        public static let activityLevelInfo = "progress.activity-level.info"
        /// The close button on Activity level's info sheet.
        public static let activityLevelInfoClose = "progress.activity-level.info.close"
        /// Navigation-bar share button (presents the system share sheet).
        public static let share = "progress.share"
        /// The "Connect Apple Health" CTA button, shown (in place of the steps chart) only when
        /// HealthKit authorization is denied - assert it visible to confirm the denied-steps state.
        public static let connectHealth = "progress.connect-health"
        /// Previous-month chevron on the Activity-calendar card.
        public static let calendarPreviousMonth = "progress.calendar.previous-month"
        /// Next-month chevron on the Activity-calendar card (disabled on the current month).
        public static let calendarNextMonth = "progress.calendar.next-month"
    }

    /// `GalleryListFeature` — the species collection grid, its progress header, and the
    /// "Browse all species" link.
    public enum Gallery {
        /// Root anchor (on the list `ScrollView`); assert visible to confirm the Gallery tab is
        /// shown — a Tank test also uses it to check the creatures pill switched tabs.
        public static let root = "gallery"
        /// A species cell, keyed by the stable `Species.id`. Covers both the raised and the
        /// not-yet-raised states: which of the two it is decides where the tap lands, and a
        /// suite that wants one specific species needs the id, not a positional `boundBy:`.
        /// (Positional selection stopped working when the grid became catalog-ordered rather than
        /// newest-first.)
        public static func cell(_ speciesID: String) -> String { "gallery.cell.\(speciesID)" }
        /// One biome's block in the grid, keyed by theme. Assert its existence to confirm the
        /// whole catalog rendered, not just the collected part of it.
        public static func section(_ theme: SpeciesTheme) -> String {
            switch theme {
            case .freshwater:   "gallery.section.freshwater"
            case .tropicalReef: "gallery.section.tropical-reef"
            case .deepSea:      "gallery.section.deep-sea"
            case .satoyama:     "gallery.section.satoyama"
            case .amazon:       "gallery.section.amazon"
            }
        }
        /// The toolbar button that pushes the encyclopedia. It sat beneath the grid until the
        /// collection rework put 32 cells and five section headers above it; a browse destination
        /// you have to scroll past everything to reach is one nobody reaches.
        public static let browseAllSpecies = "gallery.browse-all-species"
        /// Toolbar button sharing the whole roster as one card — distinct from
        /// a row's single-creature share.
        public static let shareRoster = "gallery.share-roster"
        /// The first-run line above the grid (shown only when nothing has been raised yet). The
        /// grid itself is never empty — it always draws every species — so this is a banner
        /// rather than a replacement for it.
        public static let emptyState = "gallery.empty-state"
    }

    /// `SpeciesRosterFeature` — every creature the user has raised of one species, pushed when a
    /// grid cell holds two or more. A cell holding exactly one skips straight to `GalleryEntry`.
    public enum SpeciesRoster {
        /// Root anchor (on the roster `ScrollView`); assert visible to confirm the push landed.
        public static let root = "species-roster"
        /// One raising. Every row carries this id, so a suite counts them or taps one via
        /// `boundBy:`.
        public static let row = "species-roster.row"
    }

    /// `GalleryEntryFeature` — the archived-creature detail pushed when a gallery cell is tapped.
    /// (Distinct from `CreatureDetail`, the Tank long-press sheet for the *active* creature.)
    public enum GalleryEntry {
        /// Root anchor (on the detail `ScrollView`); assert visible to confirm the push landed.
        public static let root = "gallery-entry"
        /// Toolbar share button (presents the system share sheet).
        public static let share = "gallery-entry.share"
        /// The growth-stage scrubber slider (multi-stage species only) and the caption beneath it
        /// ("Polyp · Stage 1 of 6"), which updates as the slider moves. A test drives the slider
        /// and asserts the caption changed.
        public static let stageSlider = "gallery-entry.stage-slider"
        public static let stageCaption = "gallery-entry.stage-caption"
    }

    /// `EncyclopediaFeature` — the browsable species reference, pushed from Gallery's
    /// "Browse all species" button. One themed section per biome, every one of them readable.
    public enum Encyclopedia {
        /// Root anchor (on the list `ScrollView`); assert visible to confirm the push landed.
        public static let root = "encyclopedia"
        /// A species row — tapping it pushes the species detail onto the navigation stack.
        /// Keyed by the stable `Species.id` (kebab-case, frozen post-ship).
        public static func speciesCell(_ id: String) -> String { "encyclopedia.species.\(id)" }
        /// The pushed species detail screen (root anchor on its `ScrollView`). Dismissed via the
        /// system back chevron, so there's no dedicated close-button id.
        public static let speciesDetail = "encyclopedia.species-detail"
        /// The species' name and scientific name under the entry's photograph, one element.
        /// The App Store deck's 07_Facts frame lays the fact it lifts out over the photograph,
        /// just above it.
        public static let speciesName = "encyclopedia.species-name"
        /// The "Did you know?" heading over an entry's description and facts.
        public static let didYouKnow = "encyclopedia.did-you-know"
        /// A species' did-you-know fact on its entry, by its number (1 to 3): the row, its
        /// sparkle and its words. On a container, so the words inside keep their own element;
        /// the App Store deck's 07_Facts frame records where one sits.
        public static func fact(_ index: Int) -> String { "encyclopedia.fact.\(index)" }
        /// The "Raise this one next" CTA on the species detail — switches to the Tank tab and
        /// opens the new-tank flow seeded with this species.
        public static let raiseNext = "encyclopedia.species-detail.raise-next"
        /// The line that replaces that CTA while a tank is already in progress. Asserting on this
        /// is how a suite proves the mid-tank guard is live rather than merely styled.
        public static let raiseNextBlocked = "encyclopedia.species-detail.raise-next-blocked"

        /// A row in the Varieties list, which pushes that variety's own entry. Per variety,
        /// because a suite driving this has to pick one of five and the id is the only thing
        /// that tells them apart - the rows differ by name and colour, neither of which a
        /// selector can match on across nine languages.
        ///
        /// Present only where the row actually goes somewhere: the tank's creature-detail
        /// sheet draws the same rows as plain reference lines, with no chevron and no id.
        public static func varietyRow(_ variantID: String) -> String {
            "encyclopedia.variety-row.\(variantID)"
        }

        /// The pushed morph entry (root anchor on its `ScrollView`). Dismissed via the system
        /// back chevron, so there's no dedicated close-button id.
        public static let morphDetail = "encyclopedia.morph-detail"

        /// The "Wear" CTA on the morph entry - switches to the Tank tab and opens the colour
        /// morph sheet on this variety.
        public static let morphWear = "encyclopedia.morph-detail.wear"

        /// The line that stands in for that CTA in the three states with nothing to wear the
        /// variety onto. Asserting on it is how a suite proves the guard is live rather than
        /// merely styled, exactly as `raiseNextBlocked` does one level up.
        public static let morphWearStatus = "encyclopedia.morph-detail.wear-status"
    }

    /// `CreatureDetailFeature` — the "Your creature" long-press detail sheet.
    public enum CreatureDetail {
        /// Root anchor: assert visible to confirm the detail sheet is presented.
        public static let root = "creature-detail"
        /// Toolbar close button.
        public static let close = "creature-detail.close"
        /// The inline rename field. The edit commits to `currentTank.companionName` on close
        /// (the X), not on swipe-down.
        public static let nameField = "creature-detail.name-field"
    }

    /// The changelog screen pushed from Settings. Read-only, so the root anchor
    /// is all a test needs: it sits on the `ScrollView`, which holds an id
    /// without leaking it into descendants the way a bare stack would.
    public enum WhatsNew {
        public static let root = "whats-new"
        /// The "New" capsule. Tagged on the component, so one identifier covers both
        /// the release headers here and the Settings row that leads to them.
        public static let newBadge = "whats-new.new-badge"
        /// Close button on the auto-presented sheet. Absent when the screen is *pushed*
        /// from Settings, where the system back chevron is the only exit.
        public static let close = "whats-new.close"
    }

    /// `SettingsFeature` — the Settings tab. Each row is a `Button`; sheets/pushes fan out from
    /// them. Rows are tagged so a suite can drive each without matching localized titles.
    public enum Settings {
        public static let locationRow = "settings.location-row"

        /// Root anchor (on the list `ScrollView`); assert visible to confirm the Settings tab.
        public static let root = "settings"
        /// The Widgets section at the top of the screen: "How to add" beside its header, and
        /// the medium and small widgets drawn with the reader's own tank. Each is a `Button`
        /// opening the widget how-to (`widgetGuideSheet`). The widgets sit in a horizontal
        /// scroll view, medium first, so on a phone the small one runs past the screen's edge
        /// and is not hittable until scrolled to.
        public static let widgetsHowToAdd = "settings.widgets.how-to-add"
        public static let widgetPreviewSmall = "settings.widgets.small"
        public static let widgetPreviewMedium = "settings.widgets.medium"
        /// Permissions-section rows showing connection status. Each is a `Button` whose accessibility
        /// label combines its title with the status text ("Apple Health, Not connected" /
        /// "Notifications, Disabled") — a denied-permission test asserts that suffix. Tapping
        /// deep-links to the system Settings app.
        public static let healthKitRow = "settings.healthkit"
        public static let notificationsRow = "settings.notifications"
        /// The ambient-sound toggle row (whole row is the button; it wraps a read-only switch).
        public static let soundToggle = "settings.sound-toggle"
        public static let weatherToggle = "settings.weather-toggle"
        /// Appearance-section rows — force Light/Dark or follow the System setting.
        /// Each is a `Button` carrying `.isSelected` when it's the active mode.
        public static let appearanceSystem = "settings.appearance-system"
        public static let appearanceLight = "settings.appearance-light"
        public static let appearanceDark = "settings.appearance-dark"
        /// Language row — deep-links to the system per-app Settings pane, where iOS
        /// surfaces "Preferred Language" for any build shipping 2+ localizations.
        public static let languageRow = "settings.language"
        /// Help-section rows. The widget how-to has no row here any more: the Widgets section at
        /// the top opens it (`widgetsHowToAdd`, `widgetPreviewMedium`, `widgetPreviewSmall`), and
        /// the row's `settings.widget-guide` went with it, not to be reused.
        public static let replayOnboardingRow = "settings.replay-onboarding"
        public static let feedbackRow = "settings.feedback"
        /// "Website" row, and the in-app web screen it pushes (a `HostedWebPageView` over the
        /// public landing page, the same component the legal rows use).
        public static let websiteRow = "settings.website"
        public static let websiteScreen = "settings.website-screen"
        /// Share button in that screen's navigation bar - sends the page's URL, not a card.
        public static let websiteShare = "settings.website-screen.share"
        /// "What's New" row - pushes the changelog screen, anchored as `WhatsNew.root`.
        public static let whatsNewRow = "settings.whats-new"
        /// About-section legal rows (each pushes `LegalDocumentView`, anchored as `Legal.root`).
        public static let privacyRow = "settings.privacy"
        public static let termsRow = "settings.terms"
        /// "Write a Review" row — deep-links out to the App Store review composer (leaves the app),
        /// so an e2e tap is not driven; tagged for presence assertions only.
        public static let writeReviewRow = "settings.write-review"
        /// The "How to add widget" instructional sheet (root) and its close button. The tank
        /// presents the same sheet once, after the purchase the onboarding tour led to, and it
        /// keeps these ids there: they shipped with the sheet and stay frozen.
        public static let widgetGuideSheet = "settings.widget-guide-sheet"
        public static let widgetGuideClose = "settings.widget-guide-sheet.close"

        /// One place's section on that sheet, by the place's kebab-case name
        /// (`settings.widget-guide-sheet.section.home-screen`): the Home Screen, the Lock
        /// Screen or the Apple Watch. A container, so a UI test finds it type-agnostically.
        /// Only the selected tab's section is on screen.
        public static func widgetGuideSection(_ place: String) -> String {
            "settings.widget-guide-sheet.section.\(place)"
        }

        /// The tabs that switch that sheet between its places: a segmented control with a
        /// segment per place, in the guide's order, shown only when there is more than one.
        /// Its segments carry no ids of their own, so a UI test picks one by index, never by
        /// its label, which is translated.
        public static let widgetGuideTabs = "settings.widget-guide-sheet.tabs"

        #if DEBUG
        /// The DEBUG section's rows, the last section of Settings in a development build and
        /// absent from every other.
        public static let debugResetTank = "settings.debug.reset-tank"
        public static let debugAddSteps = "settings.debug.add-steps"
        public static let debugFinishTank = "settings.debug.finish-tank"
        public static let debugTankTheme = "settings.debug.tank-theme"
        public static let debugCreature = "settings.debug.creature"
        public static let debugWeatherEnabled = "settings.debug.weather-enabled"
        public static let debugWeatherTime = "settings.debug.weather-time"
        public static let debugWeatherCondition = "settings.debug.weather-condition"
        #endif
    }

    /// `FeedbackFeature` — the feedback sheet reached from Settings → Send feedback.
    public enum Feedback {
        public static let root = "feedback"
        public static let close = "feedback.close"
        /// The free-text message field and the Send button (disabled until the message has
        /// non-whitespace text). Send itself opens the system mail composer — not driven in e2e.
        public static let messageField = "feedback.message-field"
        public static let sendButton = "feedback.send"
    }

    /// `LegalDocumentView` (`SharedUI`) — the pushed Privacy / Terms screen, shared by Settings
    /// and the Paywall footer. One anchor covers both documents (a test asserts the push landed).
    public enum Legal {
        public static let root = "legal"
    }

    /// `GlanceShowcaseView` - the DEBUG-only second screen of the App Store deck's 06_Glance
    /// frame: the home-screen widget and an Apple Watch on black, for the studio to cut out.
    ///
    /// Three elements, each of its own, so no id leaks onto another: the field behind the two
    /// surfaces carries the screen's id, which the test waits on, and each surface carries one
    /// the capture records its frame by - the widget's tile, and the watch's whole bezel artwork,
    /// strap included, which is what the studio lays the bezel's alpha on to cut it.
    public enum GlanceShowcase {
        public static let root = "glance-showcase"
        public static let widget = "glance-showcase.widget"
        public static let watch = "glance-showcase.watch"
    }

    /// `WatchShowcaseView` - the DEBUG-only App Store **watch deck** frames, which render one
    /// watch page inside a real watch point canvas so the capture can be cropped to the exact
    /// watch pixel size.
    ///
    /// One id for both pages, and for the same reason `GlanceShowcase` has one for its whole
    /// screen: the view collapses to a single accessibility element, so there are no descendants
    /// for the id to leak onto. Which page is showing is decided by the launch argument, not by
    /// the selector, so the two tests wait on the same id.
    public enum WatchShowcase {
        public static let root = "watch-showcase"
    }

    /// `WaterShowcaseView` - the DEBUG-only water behind an App Store screenshot, drawn full
    /// screen with nothing over it so the capture is the water alone.
    ///
    /// One id for the whole screen, for the reason the two showcases above have one: the
    /// view collapses to a single element, with no descendants for the id to leak onto.
    public enum WaterShowcase {
        public static let root = "water-showcase"
    }
}
