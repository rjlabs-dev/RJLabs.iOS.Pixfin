import Foundation

public enum AnalyticsValue: Hashable, Sendable {
    case string(String)
    case int(Int)
    case decimal(Decimal)
    case bool(Bool)
}

public enum AnalyticsEventId: String, Sendable {
    // MARK: Onboarding
    /// Arrival at an onboarding step - the funnel's backbone.
    ///
    /// Emitted on every step change rather than on the button that caused one, because the
    /// tour is a paged `TabView`: a swipe advances it and taps no button, so
    /// `onboarding_next_tapped` silently undercounts. It also covers the advances no button
    /// makes at all - the Health sheet resolving auto-advances, and its error alert advances
    /// on dismissal. Count unique users per `step` for drop-off between stages.
    case onboardingStepViewed = "onboarding_step_viewed"
    /// Advanced past a permission screen that was *already* granted, so no system sheet was
    /// shown. The third way to leave a permission step, alongside prompted/resolved and
    /// skipped - without it a returning user passes both screens invisibly.
    ///
    /// These fire whenever the launch probe finds the permission already held. That is the
    /// replayed tour, and it is also any first run whose permission outlived the app's own
    /// state.
    ///
    /// An earlier version of this note claimed the second case could not happen, reasoning
    /// that a first install is never `granted` because the probe runs before anything has
    /// been asked for. A device log on 2026-09-05 disproves it: a first run - `is_replay`
    /// false, no prompt, no resolve - emitted `onboarding_notifications_continued` and
    /// completed `notifications_granted: true`. iOS keeps notification authorization across a
    /// delete-and-reinstall inside its grace window, and a restored backup does the same, so
    /// a returning user arrives with `hasSeenOnboarding` false and the permission in hand.
    /// Those are exactly the people the old reading would have filed as replays.
    ///
    /// A step meaning "left this screen forwards" is still the union of `continued` and
    /// `resolved`. But do not read `continued` alone as a replay count: `is_replay` is what
    /// separates the two populations, and it rides on every onboarding event.
    case onboardingHealthKitContinued = "onboarding_health_kit_continued"
    case onboardingNotificationsContinued = "onboarding_notifications_continued"
    case onboardingNextTapped              = "onboarding_next_tapped"
    /// A creature on one of the pitch pages answered a tap. The pages' creatures float and
    /// react the way the tank's do, and this is what says whether anyone plays with them
    /// before they have a tank of their own - on pages most people otherwise pass in about
    /// a second.
    ///
    /// Carries `step` (which page), `species_id`, and the stage as both `creature_stage`
    /// and `creature_stage_index`, the shape `tank_creature_tapped` carries. A tap on a
    /// creature already mid-reaction still counts, as it does in the tank: the reaction is
    /// dropped, the touch was not.
    case onboardingCreatureTapped          = "onboarding_creature_tapped"
    /// The double-tap counterpart. Its own id rather than a `gesture` property, matching the
    /// tank's split between `tank_creature_tapped` and `tank_creature_double_tapped`.
    case onboardingCreatureDoubleTapped    = "onboarding_creature_double_tapped"
    case onboardingHealthKitPrompted       = "onboarding_health_kit_prompted"
    case onboardingHealthKitResolved       = "onboarding_health_kit_resolved"
    case onboardingHealthKitFailed         = "onboarding_health_kit_failed"
    case onboardingHealthKitSkipped        = "onboarding_health_kit_skipped"
    case onboardingHealthKitSettingsOpened = "onboarding_health_kit_settings_opened"
    case onboardingNotificationsPrompted   = "onboarding_notifications_prompted"
    case onboardingNotificationsResolved   = "onboarding_notifications_resolved"
    case onboardingNotificationsFailed     = "onboarding_notifications_failed"
    case onboardingNotificationsSkipped    = "onboarding_notifications_skipped"
    case onboardingNotificationsSettingsOpened = "onboarding_notifications_settings_opened"
    case onboardingCompleted               = "onboarding_completed"

    // MARK: Encyclopedia
    case encyclopediaCatalogViewed         = "encyclopedia_catalog_viewed"
    case encyclopediaSpeciesTapped         = "encyclopedia_species_tapped"
    case encyclopediaLockedSectionTapped   = "encyclopedia_locked_section_tapped"

    // MARK: HealthSync
    case healthSyncAuthorizationChanged    = "health_sync_authorization_changed"
    case healthSyncObservationStarted      = "health_sync_observation_started"
    case healthSyncWaterWriteFailed        = "health_sync_water_write_failed"

    // MARK: Progression
    case progressionCreatureAdvanced       = "progression_creature_advanced"
    case progressionTankCompleted          = "progression_tank_completed"
    case progressionStepsBarFilled         = "progression_steps_bar_filled"

    // MARK: Paywall
    case paywallViewed                     = "paywall_viewed"
    case paywallPlanSelected               = "paywall_plan_selected"
    case paywallSubscribeTapped            = "paywall_subscribe_tapped"
    case paywallPurchaseSucceeded          = "paywall_purchase_succeeded"
    case paywallPurchaseCancelled          = "paywall_purchase_cancelled"
    case paywallPurchaseFailed             = "paywall_purchase_failed"
    case paywallPurchasePending            = "paywall_purchase_pending"
    case paywallRestoreTapped              = "paywall_restore_tapped"
    case paywallRestoreSucceeded           = "paywall_restore_succeeded"
    case paywallRestoreEmpty               = "paywall_restore_empty"
    case paywallRestoreCancelled           = "paywall_restore_cancelled"
    case paywallRestoreFailed              = "paywall_restore_failed"
    /// "Have a code? Redeem it" - on the guided flow's first page, and under Restore on
    /// both presentations. Carries the funnel like every step, plus `step` on the guided
    /// flow, which is what separates the first page's link from the plans page's.
    case paywallRedeemCodeTapped           = "paywall_redeem_code_tapped"
    /// The entitlement read back after Apple's redemption sheet closed was premium, so a
    /// code went through from this sheet. Inferred, because the sheet itself reports
    /// nothing. It is the third way a presentation can end with the person premium,
    /// beside a purchase and a restore, and without it a redemption read as an
    /// impression with no outcome. Which plan and which offer live on
    /// `offer_code_redeemed`; this is the half that knows the surface.
    case paywallRedeemCodeSucceeded        = "paywall_redeem_code_succeeded"
    case paywallDismissed                  = "paywall_dismissed"
    case paywallTermsTapped                = "paywall_terms_tapped"
    case paywallPrivacyTapped              = "paywall_privacy_tapped"
    /// StoreKit returned no usable products, so the sheet is showing redacted
    /// price skeletons and a retry instead of prices. Carries the entry point like
    /// every other step of the funnel - not because a price fetch depends on the
    /// surface that opened the paywall, but because a surface's conversion rate is
    /// only readable against how often its impressions arrived with no prices at
    /// all, which is a per-surface ratio.
    case paywallPricesLoadFailed           = "paywall_prices_load_failed"
    /// The retry under the plan rows. Only reachable while the fetch has failed,
    /// and guarded on that, so it never counts a no-op.
    case paywallPricesRetryTapped          = "paywall_prices_retry_tapped"
    /// The transaction-abandonment offer went up: a cancel at Apple's sheet
    /// from the yearly plan was answered with the monthly plan. Fires beside
    /// `paywall_purchase_cancelled`, never instead of it; `plan` is the plan
    /// cancelled from.
    case paywallRecoveryShown              = "paywall_recovery_shown"
    /// The offer's button was tapped. `plan` is the plan taken (monthly); the
    /// `paywall_subscribe_tapped` that follows carries the same plan.
    case paywallRecoveryAccepted           = "paywall_recovery_accepted"
    /// A page of the guided (three-page) paywall came on screen, by Continue
    /// or by swipe. `paywall_viewed` covers the opening page; this reports
    /// the arrivals after it, with `step` naming the page.
    case paywallStepViewed                 = "paywall_step_viewed"
    /// One of the paywall's benefit rows scrolled into view. `benefit` names the
    /// row and `position` is its 1-based place in the list.
    ///
    /// It exists because the standard sheet is long and its order was rebuilt
    /// around that: prices at the top, seven benefit rows below them, the fine
    /// print last, and the CTA pinned outside the scroll so it cannot be missed.
    /// How far down a reader travels is the thing none of the other events can
    /// answer - `paywall_viewed` counts arrivals and `paywall_subscribe_tapped`
    /// counts the tap, and somebody can do the second without ever passing the
    /// first screenful.
    ///
    /// **Read it as a depth profile, not as seven separate events.** The share of
    /// impressions reaching each `position` is the drop-off curve down the sheet;
    /// the last row arriving is as close to "read the whole thing" as this screen
    /// can report, since only the disclosure and the legal links sit below it.
    /// `position` rides along so that curve needs no hardcoded copy of the order -
    /// which has already changed twice.
    ///
    /// **Once per row per presentation.** Scrolling back up and down again is the
    /// same reader seeing the same row, so it emits nothing further.
    ///
    /// Carries `presentation`, because the rows exist on both and the two are not
    /// comparable summed: the standard sheet's reader is deciding, while the
    /// guided flow's page-three reader has already been through a roster and a
    /// trial timeline. Today the entry point separates them perfectly - three of
    /// them only ever open guided and the rest only ever open standard - but that
    /// is the current wiring rather than a contract, and an event that needs a
    /// hidden mapping to be read is an event that rots.
    ///
    /// **It inherits the gate's attribution, and `species_id` there is a trap to
    /// read cold.** Like every step of this funnel it carries `entry_point` plus,
    /// where the entry point has one, the `theme` and `species_id` that did the
    /// gating - so a paywall opened from a locked Amazon angelfish tags every row
    /// with that angelfish. It does **not** describe the row: the species row
    /// draws an octopus and the journeys row a clownfish. The properties earn
    /// their place ("do people gated on Amazon read further than people gated on
    /// Deep Sea?"), but a breakdown of this event by `species_id` is answering a
    /// question about the *gate*, never about what was on screen.
    case paywallBenefitViewed              = "paywall_benefit_viewed"

    // MARK: WaterLog
    /// THE canonical "a water log happened" event — the app's core habit, and
    /// the only event that counts one. Fired once per persisted log from the
    /// single point every path converges on (`TankFeature`), with `source`
    /// naming which surface it came from. Water can be logged from the tank's
    /// quick-add FAB, the water-log sheet, or the watch; before this existed
    /// each fired a differently-named event with a different payload — and one
    /// counted taps while another counted successes — so the product's central
    /// number was a union of three events that disagreed on what they meant.
    /// The per-surface events below survive alongside it, but none of them
    /// counts a log: they measure intent (`water_log_log_tapped`), errors
    /// (`water_log_log_failed`) and watch→phone transport (`watch_log_delivered`).
    case waterLogged                       = "water_logged"
    /// The other half of the water ledger, and the counterpart to `water_logged`:
    /// additions and removals carry the same tank identity, so the two join and
    /// subtract. Without a removal side a tank's credited count could not be
    /// reconstructed from the stream at all, and the difficulty ramp those budgets
    /// are tuned against was being read from additions alone.
    ///
    /// It replaced a sheet-side success event that fired on the identical act, one
    /// for one, and carried nothing.
    case waterLogDeleted                   = "water_log_deleted"
    /// A log the cooldown refused: a tap that landed within ten seconds of the
    /// previous log (`WaterLogCooldown`). Nothing was persisted, so it is
    /// deliberately NOT a `water_logged` with a flag - it is the absence of one,
    /// and folding it in would inflate the app's central number with taps that
    /// recorded nothing.
    ///
    /// It exists because the guard is otherwise invisible. The mashing it
    /// removes was only ever discoverable in analytics, so a fix that silently
    /// erased its own evidence would leave "did the guard work, and is it
    /// costing anyone a real log?" unanswerable.
    ///
    /// Emitted from `TankFeature` only, so `source` is `tank_fab` or `watch` and
    /// never `sheet`. The sheet persists its own logs and holds no tank, so it
    /// could carry neither this payload nor the tank identity that makes it
    /// joinable - and it does not need to: a sheet tap the cooldown refused is
    /// already a `water_log_log_tapped` with no `water_logged` and no
    /// `water_log_log_failed` behind it, which is the sheet's own success rate
    /// the way that pair was always meant to be read.
    case waterLogThrottled                 = "water_log_throttled"
    case waterLogLogTapped                 = "water_log_log_tapped"
    case waterLogLogFailed                 = "water_log_log_failed"
    case waterLogDeleteSwiped              = "water_log_delete_swiped"
    case waterLogDeleteFailed              = "water_log_delete_failed"
    case waterLogRemindersOpened           = "water_log_reminders_opened"
    case waterLogDismissed                 = "water_log_dismissed"

    // MARK: Settings
    case settingsViewed                    = "settings_viewed"
    /// The Pixfin Premium card in Settings. Carries `is_premium`, because the one row
    /// opens two different things: the guided paywall for a free user, and Apple's
    /// manage-subscription sheet for a subscriber or trialist, which reports nothing of
    /// its own. The second half is the app's only cancel-intent signal. A lifetime owner's
    /// card is read-only, so their tap is not recorded at all.
    case settingsSubscriptionTapped        = "settings_subscription_tapped"
    case settingsRestoreTapped             = "settings_restore_tapped"
    case settingsRestoreSucceeded          = "settings_restore_succeeded"
    case settingsRestoreEmpty              = "settings_restore_empty"
    case settingsRestoreCancelled          = "settings_restore_cancelled"
    case settingsRestoreFailed             = "settings_restore_failed"
    /// "Redeem a code" under Restore. Carries `is_premium`, because the two tiers
    /// redeem for different reasons: a free user is taking a first code, a subscriber
    /// is most likely moving to a Lifetime one. A Lifetime owner has no row to tap.
    case settingsRedeemCodeTapped          = "settings_redeem_code_tapped"
    case settingsHealthKitTapped           = "settings_health_kit_tapped"
    case settingsNotificationsTapped       = "settings_notifications_tapped"
    case settingsWidgetGuideTapped         = "settings_widget_guide_tapped"
    case settingsAppearanceChanged         = "settings_appearance_changed"
    case settingsLanguageTapped            = "settings_language_tapped"
    case settingsSoundToggled              = "settings_sound_toggled"
    case settingsReplayOnboardingTapped    = "settings_replay_onboarding_tapped"
    case settingsWebsiteTapped             = "settings_website_tapped"
    case settingsWebsiteShareTapped        = "settings_website_share_tapped"
    case settingsPrivacyTapped             = "settings_privacy_tapped"
    case settingsTermsTapped               = "settings_terms_tapped"
    case settingsFeedbackTapped            = "settings_feedback_tapped"
    case settingsWriteReviewTapped         = "settings_write_review_tapped"
    case settingsWhatsNewTapped            = "settings_whats_new_tapped"
    case whatsNewAutoPresented             = "whats_new_auto_presented"

    // MARK: Feedback
    case feedbackSendTapped                = "feedback_send_tapped"
    case feedbackSent                      = "feedback_sent"
    case feedbackCancelled                 = "feedback_cancelled"
    case feedbackFailed                    = "feedback_failed"
    case feedbackDismissed                 = "feedback_dismissed"

    // MARK: ThemePicker
    case themePickerViewed                 = "theme_picker_viewed"
    case themePickerSelected               = "theme_picker_selected"
    case themePickerLocked                 = "theme_picker_locked"
    case themePickerContinued              = "theme_picker_continued"
    case themePickerJourneyViewed          = "theme_picker_journey_viewed"
    case themePickerJourneySelected        = "theme_picker_journey_selected"
    case themePickerJourneyLocked          = "theme_picker_journey_locked"
    case themePickerJourneyContinued       = "theme_picker_journey_continued"
    case themePickerSpeciesViewed          = "theme_picker_species_viewed"
    case themePickerSpeciesSelected        = "theme_picker_species_selected"
    case themePickerSpeciesContinued       = "theme_picker_species_continued"
    case themePickerNamingViewed           = "theme_picker_naming_viewed"
    case themePickerConfirmed              = "theme_picker_confirmed"

    // MARK: Morph
    //
    // The offer's whole point is creating payers rather than revenue, so the
    // funnel matters more than the totals: `viewed` is the denominator,
    // `declined` is what gives it a shape, and `applied` is the only one that
    // says a tank actually carries a morph - with `is_premium` saying whether
    // that morph was paid for.
    /// The naming step's morph row was on screen - the first funnel's impression.
    ///
    /// Carries `morph_entry_point: creature_naming`, constant because nothing
    /// else emits it. See the note on that property: a funnel head whose
    /// downstream events name their surface while it does not can only be
    /// turned into a rate by someone who already knows which feature file emits
    /// which event.
    ///
    /// **No `variant_id`**, on the rule `morph_button_tapped` below keeps: a head
    /// names a morph only when the creature already has one, and this fires on
    /// the step's first load, before anything can have been chosen. It carried
    /// the row's preview until that was read off a device log, which is the
    /// species' first variety by construction - so every naming impression piled
    /// onto the variety that leads its species, and nothing in it said more than
    /// `species_id` already does.
    case morphOfferViewed                  = "morph_offer_viewed"
    /// The morph button on the tank, which is the only morph surface a user
    /// meets more than once a fortnight - the naming step it shares the sheet
    /// with opens once per tank, and a tank runs about fifteen days.
    ///
    /// The second funnel's impression, carrying `morph_entry_point: tank` on the
    /// same rule as the head above.
    ///
    /// **`variant_id` here is the morph the creature is wearing, and is absent
    /// on a canonical tank** - which is also exactly what the button draws, so
    /// the property names the art. The two used to part company: the button
    /// drew the catalog's first entry when nothing was worn, and reporting that
    /// made one property name mean two things on one event and piled every
    /// canonical tap in the app onto whichever variety leads its species.
    ///
    /// **It does not always match the `morph_offer_opened` it seats a beat
    /// later, and should not.** That event reports what the sheet opened on,
    /// this one what the creature wears, and they differ on a tank that has never
    /// owned a morph: its strip has no way back, so the sheet opens on the first
    /// variety while this carries nothing. They agree whenever a morph is worn,
    /// and after a revert, where both are absent.
    ///
    /// Carries the tank too, which the rest of the funnel between here and
    /// `morph_applied` does not: those events come from `MorphOffer`, a leaf
    /// that knows nothing about tanks, while this one is emitted from a target
    /// holding one. Without it the tank surface had a terminal step that splits
    /// by `tank_ordinal` and a denominator that did not.
    case morphButtonTapped                 = "morph_button_tapped"
    case morphOfferOpened                  = "morph_offer_opened"
    /// The selector strip moved onto a variety - the only record of what anyone
    /// actually looks at.
    ///
    /// Without it the funnel saw exactly two morphs per sheet: the one it opened
    /// on, and the one that was bought. Everything considered in between was
    /// invisible, and a sheet browsed end to end and then closed reported
    /// interest in nothing at all - which is most opens, since the whole point
    /// of the strip is comparing varieties.
    ///
    /// **Read it against `morph_offer_opened`'s own `variant_id`, never on its
    /// own.** The opening entry is on screen without a tap, so it is
    /// systematically under-counted here while every other variety can only
    /// arrive by one.
    case morphVariantSelected              = "morph_variant_selected"
    case morphPurchaseTapped               = "morph_purchase_tapped"
    case morphPurchaseSucceeded            = "morph_purchase_succeeded"
    case morphPurchaseCancelled            = "morph_purchase_cancelled"
    /// Ask to Buy. Its own id rather than a failure: nothing went wrong, the
    /// purchase is waiting on a parent and will land through the unfinished
    /// queue later.
    case morphPurchasePending              = "morph_purchase_pending"
    case morphPurchaseFailed               = "morph_purchase_failed"
    case morphDeclined                     = "morph_declined"
    /// The "free with Premium" line on the offer sheet. Its paywall lands with
    /// entry point `morph_offer` - the only one that opens from a sale rather
    /// than from something locked.
    case morphUpsellTapped                 = "morph_upsell_tapped"
    /// A tank actually carries a morph. Fires at creation when one was picked
    /// in the new-tank flow, and again on a mid-tank apply, so its
    /// `morph_entry_point` is what separates the surfaces' conversion. Not
    /// `entry_point`, which is the paywall's property - a query written from an
    /// earlier version of this note would have read that one and found nothing.
    ///
    /// **`is_premium` says whether the morph was paid for.** A free user reaches
    /// this through a $0.99 purchase, a spent credit, or by putting back a morph
    /// the tank already bought; a subscriber reaches it free. Without the tier
    /// every route arrived as the same payload while the funnel heads split by
    /// tier, so an apply rate had a per-tier denominator and a merged numerator.
    /// Sales themselves are still counted by `morph_purchase_succeeded`.
    case morphApplied                      = "morph_applied"
    /// A morph taken back off, leaving the species' own colouring. Its own id
    /// rather than a `morph_applied` carrying no morph: that event is the
    /// purchase funnel's terminal step, and a change of mind is not a
    /// completion of it. `variant_id` is the morph that was removed, and the
    /// rest of the payload is `morph_applied`'s, `is_premium` included, so the
    /// two stay readable against each other.
    case morphReverted                     = "morph_reverted"

    // MARK: Tank
    case tankViewed                        = "tank_viewed"
    /// The empty tank's "Create your first tank". With `tank_start_new_tapped`, one of the
    /// two doors into the new-tank flow, and like every step of that flow it carries
    /// `is_premium`: its denominator is `tank_viewed`, which splits by tier, and the flow's
    /// own first event cannot stand in for it, since both doors lead there.
    case tankCreateFirstTapped             = "tank_create_first_tapped"
    /// The completed tank's "Start a new tank" - the other door into the new-tank flow,
    /// carrying `is_premium` for the same reason. The one where a bare count merged the most:
    /// both tiers finish tanks and come through it.
    case tankStartNewTapped                = "tank_start_new_tapped"
    /// The Water quick-stat pill was tapped, opening the water-log sheet.
    ///
    /// Carries `today_count`, the number the pill was showing. It is the sheet's
    /// **denominator**: `screen(water_log)` is re-announced every time the
    /// reminders sheet closes back onto it, so that counts appearances rather
    /// than visits, and this tap is the only event that fires once per visit.
    /// Paired with `water_log_dismissed`'s own `today_count` it makes a visit's
    /// effect a subtraction rather than a walk back through whatever change
    /// events happened to fire in between.
    case tankViewLogsTapped                = "tank_view_logs_tapped"
    case tankCreatureTapped                = "tank_creature_tapped"
    case tankCreatureDoubleTapped          = "tank_creature_double_tapped"
    case tankCreatureLongPressed           = "tank_creature_long_pressed"
    /// The creature's NAME, on the tank's top row, was tapped - the second door to the
    /// same detail sheet the long-press opens.
    ///
    /// Its own id rather than a `source` on `tank_creature_long_pressed`, for the reason
    /// the Reminders pill has one: across 90 days the long-press fired 8 times from 4
    /// people and every one of them was a developer device, while 9 real users tapped the
    /// creature ~70 times between them. So the number worth reading is how many visits a
    /// labelled, visible door produces that a gesture with no affordance never did, and
    /// one merged count cannot answer it.
    case tankCreatureNameTapped            = "tank_creature_name_tapped"
    /// The Stats pill on the tank was tapped.
    ///
    /// The Stats quick-stat pill - a chart icon, no count - which opens the Stats sheet.
    ///
    /// **The case and its raw value deliberately disagree.** The pill carried the
    /// days-active count until that number moved into the screen it opens, and the wire
    /// id is frozen because it identifies the same control across releases - renaming it
    /// would split the history of a shipped event in two for a cosmetic gain. The Swift
    /// name is not a wire contract, so it says what the control actually is; leaving it
    /// as `tankPillDaysTapped` only pushed the misnomer one layer up, onto every reader
    /// and every test. Same split the `daysPill` accessibility id keeps, and the same
    /// one the snowflake moray's `glass-eel` / `elver` stage ids keep.
    ///
    /// **Carries `is_premium`, and it is the Stats screen's visit count.** `$screen: stats`
    /// and `stats_viewed` fire again every time a locked card's paywall closes back over the
    /// screen - six times in one visit on a device log - so this tap is the only event that
    /// fires once per visit. It shipped bare, which left the visit count with a merged
    /// numerator against `tank_viewed`'s split denominator. The tier rather than anything the
    /// pill shows, because the pill shows nothing, and the tier is what decides whether the
    /// screen it opens is one free card over five locks or six live ones.
    case tankPillStatsTapped               = "tank_pill_days_tapped"
    /// The Reminders pill on the active tank was tapped.
    ///
    /// Its own id rather than a `source` on `water_log_reminders_opened`, matching how
    /// the share action is split per surface: the two are the reason this pill exists.
    /// Reminders were reachable only from inside the water-log sheet, and across the
    /// whole install base that route opened the screen zero times - so the number worth
    /// reading is how many visits the pill produces that the buried entry never did,
    /// which one merged count cannot answer.
    ///
    /// Carries `enabled_count`, the number the pill was showing. Without it the event
    /// says the door was opened and nothing about who opened it, and the question this
    /// pill was built to answer is specifically whether it reaches the users with NO
    /// reminders set.
    case tankPillRemindersTapped           = "tank_pill_reminders_tapped"
    /// The connect-Health prompt under the steps bar was tapped. Its denominator is
    /// `tank_connect_health_viewed`, and the two carry the same payload so they split the
    /// same way.
    case tankConnectHealthTapped           = "tank_connect_health_tapped"
    /// The connect-Health prompt was on a tank screen someone was looking at - the
    /// impression `tank_connect_health_tapped` is divided by.
    ///
    /// Two notes here named other denominators, and both were wrong. `tank_viewed` cannot
    /// say the prompt was visible: it shows when steps are unreadable on an active tank,
    /// and that answer comes from an async HealthKit probe that resolves *after* the tank
    /// view loads - in production `tank_viewed` led the probe by 4ms to 706ms, every time -
    /// so a property on it would only ever report the optimistic pre-probe default.
    /// `health_sync_authorization_changed { granted: false }` replaced it and could not say
    /// so either: it fires once per process whether or not a tank exists, while the prompt
    /// needs an active one. A device log showed the gap - the only `granted: false` of a
    /// session fired on the empty tank, under the onboarding paywall, and when a tank was
    /// created later in that session the prompt went up with nothing to record it.
    ///
    /// So the prompt reports itself, on the same appearances `tank_viewed` counts. Beside
    /// that event whenever a report of the tank finds the prompt drawn - a new tank, a tab
    /// switch, a sheet closing, a pop, an owed launch report - and from the access answer's
    /// own arrival when that answer is what puts it on a screen already in front of
    /// someone. A return to the foreground is not an appearance, exactly as it is not one
    /// for `tank_viewed`, so a trip to the Health app and back adds nothing.
    ///
    /// Carries `tank_id`, `tank_ordinal` and `water_segment`, like the tap.
    case tankConnectHealthViewed           = "tank_connect_health_viewed"
    // Paired with `settingsSoundToggled` rather than named after the pill it
    // sits in: the same preference is flipped from two places, and the useful
    // read is on/off rate across both, with the id naming which surface did it.
    case tankSoundToggled                  = "tank_sound_toggled"
    case tankCreated                       = "tank_created"
    case tankArchivedToGallery             = "tank_archived_to_gallery"
    case tankCompletionPushScheduled       = "tank_completion_push_scheduled"
    case tankCompletionPushFailed          = "tank_completion_push_failed"
    case tankReviewPromptRequested         = "tank_review_prompt_requested"
    case tankCompletionShareTapped         = "tank_completion_share_tapped"
    case tankProgressShareTapped           = "tank_progress_share_tapped"

    // MARK: WaterReminders
    /// The reminders screen's impression, carrying the schedule the user ARRIVED
    /// with. `water_reminders_dismissed` reports what they leave with, and on its
    /// own that cannot separate a visit that changed something from one that
    /// looked and left: a returning user dismisses a non-empty schedule either
    /// way. The pair makes the visit's effect a subtraction rather than a walk
    /// back through the add / delete / toggle events between them.
    case waterRemindersViewed              = "water_reminders_viewed"
    case waterRemindersAuthRequested       = "water_reminders_auth_requested"
    case waterRemindersAuthResolved        = "water_reminders_auth_resolved"
    case waterRemindersAuthFailed          = "water_reminders_auth_failed"
    case waterRemindersAdded               = "water_reminders_added"
    case waterRemindersTimeChanged         = "water_reminders_time_changed"
    case waterRemindersToggled             = "water_reminders_toggled"
    case waterRemindersDeleted             = "water_reminders_deleted"
    case waterRemindersScheduleFailed      = "water_reminders_schedule_failed"
    case waterRemindersDismissed           = "water_reminders_dismissed"

    // MARK: Gallery
    case galleryViewed                     = "gallery_viewed"
    case galleryRecordTapped               = "gallery_record_tapped"
    case galleryShareTapped                = "gallery_share_tapped"
    case galleryRosterShareTapped   = "gallery_roster_share_tapped"
    case galleryFreeCapOverlayTapped       = "gallery_free_cap_overlay_tapped"
    case galleryBrowseSpeciesTapped        = "gallery_browse_species_tapped"
    /// A species cell in the collection grid. Carries whether that species had
    /// been raised, so the grid's two halves - filled slots and empty ones -
    /// can be told apart without joining against the roster.
    case gallerySpeciesTapped              = "gallery_species_tapped"
    /// A species cell in a biome the user has not subscribed to.
    case galleryLockedBiomeTapped          = "gallery_locked_biome_tapped"
    /// The free-cap banner on the gallery header.
    case galleryCapBannerTapped            = "gallery_cap_banner_tapped"
    /// The per-species roster, opened from any collected species cell - a species
    /// raised once included, which used to skip straight to the creature's entry.
    case gallerySpeciesRosterViewed        = "gallery_species_roster_viewed"
    case galleryEntryViewed                = "gallery_entry_viewed"

    /// A species entry was opened - from the encyclopedia catalog, or from a
    /// Gallery cell for a species not yet raised.
    ///
    /// The denominator `encyclopedia_raise_next_tapped` never had. That event
    /// exists to answer whether surfacing un-raised species makes anyone raise
    /// one, and a conversion count alone cannot: without the views it is only
    /// half the ratio. The screen this carries matters as much as the event -
    /// the entry is the Gallery's most-visited destination, and until it
    /// announced one, `$screen_name` read `gallery` for the whole time someone
    /// spent reading it, misattributing every event fired there to the grid.
    case speciesDetailViewed               = "species_detail_viewed"
    /// "Raise this one next" on a species detail - the browse-to-create
    /// conversion, and the only measure of whether surfacing un-raised species
    /// makes anyone go and raise one.
    case encyclopediaRaiseNextTapped       = "encyclopedia_raise_next_tapped"
    /// A row in a species entry's Varieties list. The denominator
    /// `morph_detail_viewed` needs, and the only measure of whether that list -
    /// which sits below a life-stage list at the bottom of a long entry - is one
    /// anybody reaches.
    case encyclopediaVarietyTapped         = "encyclopedia_variety_tapped"
    /// A colour morph's own entry was opened, with the wear state that decides
    /// whether it can offer to do anything.
    ///
    /// Its own screen as well as its own event: without one, `$screen_name` read
    /// `species_detail` for the whole time somebody spent reading a variety,
    /// misattributing every event fired there to the species entry that pushed
    /// it - the same gap the species entry itself had against `gallery`.
    case morphDetailViewed                 = "morph_detail_viewed"
    /// "Wear" on a morph entry - the browse-to-wear conversion, and the head of
    /// the third morph funnel. Everything downstream carries
    /// `morph_entry_point: encyclopedia`, so reading a variety and then buying
    /// it is separable from the naming step and from the tank's morph button -
    /// and so does this head, constant, so the rate needs no hidden mapping.
    case encyclopediaWearMorphTapped       = "encyclopedia_wear_morph_tapped"

    // MARK: Stats
    /// The Stats screen appeared, with the tier that decides what it looks like.
    ///
    /// The screen is one free card above five locked ones for a non-subscriber and six
    /// live ones for a subscriber, so `stats_unlock_tapped` had no denominator that could
    /// tell the two audiences apart: a raw tap count cannot become a conversion rate
    /// without knowing how many of the viewers could even see a lock.
    case statsViewed                       = "stats_viewed"
    case statsShareTapped                  = "stats_share_tapped"
    case statsUnlockTapped                 = "stats_unlock_tapped"
    /// A "Connect Apple Health" button on a Stats card, which opens the Health app. Its
    /// denominator is `stats_connect_health_viewed`, and the two carry the same payload so
    /// they split the same way.
    ///
    /// Counted per tap, where the impression counts once per visit, so a second trip to the
    /// Health app in one visit counts again: taps over impressions is taps per prompted visit.
    ///
    /// The action behind it existed from the start, with a note that it was there "so the
    /// future analytics event has a place to land", and nothing ever landed: of the three
    /// surfaces that send someone to the Health app - this one, the tank's prompt and the
    /// Settings row - it was the only one that recorded neither a tap nor an impression.
    case statsConnectHealthTapped          = "stats_connect_health_tapped"
    /// The Stats screen showed the connect-Health prompt - the Stats counterpart of
    /// `tank_connect_health_viewed`, and for the same reason: `stats_viewed` cannot say the
    /// prompt was up, because the screen reports itself from its load and the steps check that
    /// decides whether the prompt is drawn comes back after that.
    ///
    /// **Once per presentation of the sheet, not once per appearance**, which is where it
    /// parts from the tank's. Each locked card's Unlock opens the paywall over this screen and
    /// each close reveals it again, so counting appearances made one visit worth as many
    /// impressions as paywalls it closed - a device log recorded six for a single visit - and
    /// put that inflation on the free users working through the locks. The tank's impression
    /// can afford appearances because `tank_id` dedupes them; nothing here could.
    ///
    /// So it fires the first time the prompt is in front of someone during a presentation:
    /// when the steps check (or a failed steps read) puts it up on a screen no paywall is
    /// covering, or on that paywall's close if it went up behind one. Nothing after that
    /// counts, a return from the Health app with steps still off included.
    ///
    /// One impression however many cards draw the prompt, and `is_premium` says which count
    /// that was: one card for a free user, whose premium cards are locked, and up to five for
    /// a subscriber. Subscribing from one of those paywalls does not count it again, so that
    /// visit keeps the tier its impression was counted with.
    case statsConnectHealthViewed          = "stats_connect_health_viewed"

    // MARK: Notifications
    /// A notification was TAPPED. `tank_completion_push_scheduled` says a push
    /// was queued; only this says it brought anyone back, which is the half of
    /// the re-engagement loop that was previously unmeasured.
    case pushOpened                        = "push_opened"

    // MARK: Offer codes
    /// An App Store offer code was redeemed for one of the plans. Reported by the
    /// StoreKit transaction listener, so it counts a code redeemed anywhere - Apple's
    /// sheet in the app, the App Store, a redemption link - and it is the only event
    /// that sees the last two at all. Carries `plan` and `offer_id`, the offer's
    /// reference name, which is how campaigns are told apart. Not the code itself:
    /// StoreKit only names the offer, so every code in one offer reports as one.
    case offerCodeRedeemed                 = "offer_code_redeemed"

    // MARK: Widget
    case widgetActive                      = "widget_active"
    case widgetOpened                      = "widget_opened"

    // MARK: Watch
    /// The wrist glance, with the creature it rendered - the watch's
    /// counterpart to `tank_viewed`. It cannot ride the screen view the way
    /// every other surface's does: at load the wrist has no snapshot yet, so it
    /// fires on the first one it adopts.
    case watchTankViewed                   = "watch_tank_viewed"
    case watchLogDelivered                 = "watch_log_delivered"
}

extension AnalyticsEventId {

    /// Whether this event may reach a provider while the app is in the background.
    ///
    /// The default is **no**. The gate that reads this lives in
    /// `AnalyticsServiceImpl.flush()`; this property is only the policy.
    ///
    /// The rule the list encodes: an event is deliverable in the background when it
    /// records something that genuinely *happened* while the app was backgrounded.
    /// An event that only records that the process woke up, or that a view loaded
    /// with nobody looking, is not.
    ///
    /// iOS relaunches a terminated Pixfin on its own - a HealthKit step delivery, a
    /// message from the watch - and that relaunch connects the scene and builds the
    /// views, so everything downstream of it reported itself and a device nobody
    /// touched emitted a launch's worth of events. Measured: one device on
    /// 2026-09-16 emitted the `health_sync_*` pair at 02:37 and again at 05:11,
    /// hours after its last `Application Backgrounded` and with no `Application
    /// Opened` between them. Those inflate active days, sessions and retention with
    /// launches no user made.
    ///
    /// Four paths are real and must survive, which is why this is an allowlist and
    /// not a blanket drop:
    ///
    /// 1. **A tank completing off a step delivery.** The bar genuinely filled and
    ///    the tank genuinely archived. `tankArchivedToGallery` is the canonical
    ///    completion step - drop it and the finished tank's identity is gone, with
    ///    nothing able to report it afterwards.
    /// 2. **A wrist water log.** A real tap on a real watch with the phone in a
    ///    pocket. Dropping it puts `water_logged` permanently out of step with the
    ///    hydration log it counts.
    /// 3. **The two completion-push events.** They fire *only* in the background by
    ///    construction - the push itself is gated on `isBackground()` - so gating
    ///    them is not "fewer events", it is zero events forever, and `push_opened`
    ///    loses its denominator.
    /// 4. **An offer code redeemed outside the app.** A code entered in the App Store
    ///    or through a redemption link while Pixfin was closed is handed to the
    ///    transaction listener on the next launch, and that launch can be a background
    ///    relaunch. The listener finishes the transaction there, so it is never
    ///    delivered again: dropping the event loses the redemption for good.
    ///
    /// Deliberately absent: `watchLogDelivered`, which `WatchUI` emits on the watch,
    /// where the gate never applies at all - watchOS suspends the app when the wrist
    /// drops, so a running reducer already implies someone is looking. Listing it
    /// would be a line that can never be reached.
    ///
    /// `default` is `false`, so a new event is gated until someone decides
    /// otherwise. That is the safe direction - a new event wrongly gated is missing
    /// data in one place, where a new event wrongly sent is the noise this exists to
    /// remove - but it does mean the membership is a decision rather than something
    /// derivable. `AnalyticsBackgroundDeliveryTests` pins the exact set so widening
    /// it is deliberate.
    public var isDeliverableInBackground: Bool {
        switch self {
        // 1. A tank completing off a HealthKit step delivery - the whole cascade,
        //    because a completion reported without the beats that produced it
        //    leaves a funnel with a hole exactly where the background completions
        //    are. `progressionCreatureAdvanced` belongs here for the water side:
        //    a wrist log can cross a segment boundary and advance the creature.
        case .progressionStepsBarFilled,
             .progressionCreatureAdvanced,
             .progressionTankCompleted,
             .tankArchivedToGallery:
            return true

        // 2. A wrist water log. `waterLogThrottled` rides along because it is the
        //    same tap, refused: counting accepted wrist logs in the background
        //    while dropping the refused ones would skew the one comparison that
        //    event exists to support.
        case .waterLogged,
             .waterLogThrottled:
            return true

        // 3. Background-only by construction.
        case .tankCompletionPushScheduled,
             .tankCompletionPushFailed:
            return true

        // 4. A code redeemed while the app was closed, first seen by a background
        //    relaunch that finishes its transaction on the spot.
        case .offerCodeRedeemed:
            return true

        default:
            return false
        }
    }
}


public enum AnalyticsParameterId: String, Sendable {
    /// The changelog version an auto-presented What's New sheet was opened *from*.
    case fromVersion                = "from_version"
    case step                  = "step"
    /// Which shape of a screen an event came from, where one reducer drives two -
    /// today the paywall's `standard` sheet against its `guided` three-page flow.
    /// They are the same content reached in different frames of mind, so an event
    /// that fires on either is uninterpretable summed across them.
    ///
    /// On the paywall it rides every funnel step, the dismissal included, not only
    /// the benefit rows it was added for: a conversion rate needs its numerator and
    /// its denominator split the same way.
    case presentation          = "presentation"
    /// Which of the paywall's benefit rows an event is about - the row's stable
    /// id (`species`, `themes`, `journeys`, `morphs`, `roster`, `encyclopedias`,
    /// `stats`).
    case benefit               = "benefit"
    /// Where the thing sat in the list it was drawn in, 1-based. Carried beside
    /// an id rather than inferred from it, so a scroll-depth query needs no
    /// hardcoded copy of an order that changes.
    case position              = "position"
    /// Whether an onboarding event came from the Settings replay rather than the
    /// first-launch run. Both emit the identical event stream, so without this
    /// `onboarding_completed` can exceed installs, a replaying user is counted
    /// twice at every funnel stage, and the completion's permission booleans read
    /// as onboarding's own outcome when a replay only reports whatever the app
    /// holds by then. Every onboarding event carries it.
    case isReplay              = "is_replay"
    /// Which way the onboarding pager moved to reach a step. It swipes both ways,
    /// and an arrival from behind is not a funnel stage. Absent on the arrival
    /// that opens the tour, which has no previous step to have come from.
    case direction             = "direction"
    /// What moved the onboarding pager to reach a step - a control, or a swipe.
    ///
    /// The swipe is the reason it exists. Every deliberate exit from a permission screen
    /// reports itself, but a swipe leaves one silently, so `health_kit` could be crossed
    /// with Apple's sheet never presented and nothing in the stream to say so - leaving
    /// `onboarding_health_kit_prompted`, the denominator for `resolved`, blind to them.
    /// The pager moves one page at a time, so a forward arrival names the screen that was
    /// left: `{ step: notifications, direction: forward, via: swipe }` is exactly a
    /// HealthKit screen crossed without the prompt. Absent on the arrival that opens the
    /// tour, alongside `direction`.
    case via                   = "via"
    case granted               = "granted"
    case enabled               = "enabled"
    /// The standing state of the ambient-soundscape preference, as reported by
    /// a view event. Deliberately not the `enabled` above: that one is the state
    /// a *toggle tap* lands on, and PostHog properties are global across events,
    /// so one key meaning two things would be a mixed column.
    case soundEnabled          = "sound_enabled"
    case source                = "source"
    case mode                  = "mode"
    case healthKitGranted      = "health_kit_granted"
    case notificationsGranted  = "notifications_granted"
    /// A tank theme, kebab-case (`SpeciesTheme.analyticsName`). It means two
    /// related things depending on the event, and the event id is what says
    /// which: on `tank_created` / `tank_archived_to_gallery` it is the biome the
    /// tank IS, and on every locked-tap event (`theme_picker_locked`,
    /// `gallery_locked_biome_tapped`) plus the whole `paywall_*` funnel it is the
    /// paid biome that GATED the user. Never both on one event, so no breakdown
    /// mixes the two.
    ///
    /// On the paywall it is a refinement of `entry_point` and is present only on
    /// the four themed entry points; the rest leave it absent rather than blank.
    case theme                 = "theme"
    case speciesId             = "species_id"
    case journeyId             = "journey_id"
    /// Which surface presented the paywall - one of the thirteen `PaywallEntryPoint`
    /// cases. Seven are a tap on something gated (a locked theme, journey, biome,
    /// encyclopedia section or Stats card, and the free cap's two surfaces), two are
    /// the crown pill, gated by nothing at all, one is the Settings premium card, one
    /// is the colour-morph sheet's upsell line, and two are placements the app opens
    /// itself: after onboarding completes, and at certain tank completions. Naming a
    /// creature never opens it. Without this the conversion funnel can't be attributed
    /// to the trigger, the one thing that says where the CTAs should live.
    case entryPoint            = "entry_point"
    /// Correlation key stitching one tank's whole life together — created →
    /// logged → advanced → completed → archived → shared. `tank_ordinal` is
    /// per-person stable and nearly serves, but it isn't on every tank-scoped
    /// event and it collides across people; the id doesn't.
    case tankId                = "tank_id"
    /// The standing subscription tier of whoever is looking, on the events that
    /// report a *state* rather than a purchase.
    ///
    /// On `tank_viewed` it is the Premium crown pill's denominator: the pill and
    /// this property are the same Bool read off the same slice, so one
    /// `tank_viewed` with `is_premium: false` on anything but a completed tank
    /// *is* one impression of the crown.
    ///
    /// **Never on a purchase event**, where it is a tautology dressed as a
    /// segment: a succeeded purchase is premium by definition, and every paywall
    /// entry point is gated on *not* being premium, so both readings are
    /// constant. It rode `paywall_purchase_succeeded` until that was noticed,
    /// which also made one global property name mean two different things.
    ///
    /// On `morph_applied` / `morph_reverted` it is the same reading - the tier
    /// of whoever made the change - and it is not that tautology, because an
    /// apply is not a purchase and genuinely varies: a free user's morph was paid
    /// for, a subscriber's came free, and this is what tells the two apart.
    case isPremium             = "is_premium"
    case creatureCount         = "creature_count"
    case plan                  = "plan"
    /// The reference name of a redeemed App Store offer, on `offer_code_redeemed`.
    /// Absent rather than blank when StoreKit carried none.
    case offerId               = "offer_id"
    case todayCount            = "today_count"
    /// Whether a `water_logged` log advanced the tank, or fell past the day's
    /// 4-log progression cap. Without it the cap is invisible in the data:
    /// nothing else in the payload says how often it binds, or whether the
    /// people it binds on keep logging afterward.
    case countedTowardTank     = "counted_toward_tank"
    /// Standing state on `tank_viewed`: whether the day's water allowance was
    /// already spent when the tank tab was opened. `counted_toward_tank` counts
    /// logs that fell *past* the cap, so someone who logs exactly four emits
    /// nothing - this is what makes the reach rate, and the cap notice's
    /// impressions, countable at all. Absent when there is no allowance (no
    /// tank, a completed one, or one started before the cap shipped).
    case waterCapReached       = "water_cap_reached"
    case tankOrdinal           = "tank_ordinal"
    case creatureStage         = "creature_stage"
    case creatureStageIndex    = "creature_stage_index"
    /// Standing state on `tank_viewed`: how many water-bar segments are lit,
    /// `0...(species.stageCount - 1)`.
    ///
    /// Deliberately NOT the same number as `creature_stage_index`, though it was read as one
    /// until the creature's stage became monotonic. The stage is floored by the furthest the
    /// creature has reached, so deleting a water log moves this and leaves that where it was,
    /// and only this one says where the water bar is. Absent unless a tank is active, for the
    /// same reason `steps_segment` is.
    case waterSegment          = "water_segment"
    /// Standing state on `tank_viewed`: how many steps-bar segments are lit,
    /// `0...journey.segmentsPerBar` (5 for every v1 journey). A bucketed index,
    /// never a step count or a fraction - it describes which of the bar's
    /// segments the UI is drawing, which is app state, where a count would be a
    /// HealthKit-derived measurement of the user. Paired with `water_segment` it
    /// locates a tank on both axes and makes the held-back state - water full,
    /// steps partial, tank unfinishable - countable. Absent unless a tank is
    /// active: a completed tank's steps bar is full by the AND-gate, so including
    /// it would make a terminal 5 indistinguishable from a stuck one.
    case stepsSegment          = "steps_segment"
    case waterLogCount         = "water_log_count"
    case dayNumber             = "day_number"
    case recordsCount          = "records_count"
    /// How many of the bundled catalog's species the user has raised at least
    /// once - the collection grid's headline number, and the one that says
    /// whether the set is being worked through rather than merely revisited.
    case speciesCollected      = "species_collected"
    /// Whether the tapped species had already been raised.
    case isCollected           = "is_collected"
    /// How many creatures of one species the user has raised.
    case raisedCount           = "raised_count"
    /// Whether the species entry offered its "raise this one next" CTA.
    ///
    /// The CTA is removed mid-tank rather than disabled, so a view without it
    /// could never have converted. Pooling those into the denominator would
    /// understate the conversion rate by however many people browse between
    /// tanks - which is most of them, since a tank runs 5 to 10 days.
    case canRaiseNext          = "can_raise_next"
    /// How many hydration reminders exist.
    ///
    /// **A mutating event reports the schedule it LANDS ON; a non-mutating one reports the
    /// schedule it found.** So `water_reminders_added` / `_toggled` / `_deleted` state where
    /// they left things, while `_viewed`, `_dismissed` and `_schedule_failed` read state as
    /// it stands - which for those three is the same thing.
    ///
    /// It used to be read pre-base on all of them, because the analytics closure runs ahead
    /// of the reducer, and that is the kind of correctness nobody can see: a first-ever add
    /// reported `0`, the only value it could ever have, and deleting a lone reminder
    /// reported `1` - so an add-then-delete pair walked the count *up*. Nothing is lost by
    /// reporting the result either, since on an add it is always the prior count plus one.
    case reminderCount         = "reminder_count"
    /// How many of those reminders are switched on. Paired with `reminder_count` it
    /// separates a user who deleted a reminder from one who merely muted it, and follows
    /// the same lands-on rule - so on `water_reminders_toggled` it agrees with `enabled`
    /// rather than disagreeing with it by one.
    case enabledCount          = "enabled_count"
    /// The hour of day a reminder was set to, 0-23. What people actually pick, which is
    /// the only evidence there is for what the defaults should be.
    case hour                  = "hour"
    case freeCapApplies        = "free_cap_applies"
    case daysToComplete        = "days_to_complete"
    case family                = "family"
    case widgetCount           = "widget_count"
    case widgetFamilies        = "widget_families"
    case feedbackMessageLength = "feedback_message_length"
    case outcome               = "outcome"
    /// Which premium Stats card: the one whose Unlock CTA was tapped, and - on
    /// every `paywall_*` event from that route - the card that gated the user.
    /// Both are produced from `PaywallStatsCard`'s raw values, so the tap and
    /// the presentation it opens can be joined rather than counted separately.
    case card                  = "card"
    /// A stable, closed-set failure identifier — NOT a message. This replaced an
    /// `error_message` carrying `localizedDescription`, which localized itself
    /// into one string per shipped language and had unbounded cardinality
    /// besides, so failures could never be grouped. See
    /// `SubscriptionError.analyticsCode`.
    case errorCode             = "error_code"
    /// Purchase amount in `currency`, so revenue is analysable in PostHog rather
    /// than inferrable from plan counts alone.
    case revenue               = "revenue"
    case currency              = "currency"
    /// Which kind of notification a `push_opened` came from — the milestone
    /// push or a water reminder.
    case pushKind              = "push_kind"
    /// Which colour morph an event is about. Absent rather than empty when the
    /// creature is canonical - a blank string would show up as its own variant
    /// in a breakdown.
    case variantId             = "variant_id"
    /// Whether an unspent morph credit was already in hand when the offer was
    /// shown, which is what separates a first sale from a redemption.
    case hasCredit             = "has_credit"
    /// Whether this person has ever received a morph, carried on the paywall
    /// events so the buyer and non-buyer cohorts can be compared at all.
    ///
    /// It has to ride on the event: analytics runs with person profiles off, so
    /// there are no person properties to segment by, and without this the whole
    /// does-a-small-purchase-lead-to-a-subscription question is unanswerable.
    case hasBoughtMorph        = "has_bought_morph"
    /// Where a morph event happened - the naming step, the tank's morph button,
    /// or a variety's encyclopedia entry. Its own axis rather than folded into
    /// `source`, which already means "which of three water-logging surfaces"
    /// and would mix two unrelated vocabularies in one global property name.
    ///
    /// The whole reason the tank button exists is the guess that it converts
    /// better than a screen opened once per tank; without this the two are
    /// indistinguishable and that guess stays unmeasured.
    ///
    /// **It rides the three funnel HEADS too, where it is constant.**
    /// `morph_offer_viewed`, `morph_button_tapped` and
    /// `encyclopedia_wear_morph_tapped` are each emitted from exactly one
    /// surface, so the value never varies within any of them - and they are
    /// precisely the denominators the attributed events downstream are read
    /// against. A rate whose numerator names its surface while its denominator
    /// does not is only computable by someone who already knows which feature
    /// file emits which event, which is the hidden mapping this whole property
    /// exists to remove. Same argument `presentation` is carried on
    /// `paywall_benefit_viewed` under, and the same one that stops a constant
    /// being treated as a reason to drop a property.
    ///
    /// **It rides the `paywall_*` funnel as well, when a morph sheet's upsell line
    /// opened it** - beside `variant_id`, and absent on every other entry point.
    /// `entry_point: morph_offer` is one value whichever of the three sheets sent
    /// the user, so without this the subscriptions each surface sold were a single
    /// count. It also says which tank the paywall's `tank_ordinal` means there: the
    /// one just finished from the naming step, the one running from the others.
    case morphEntryPoint       = "morph_entry_point"
    /// How many morphs the species offered when the row was shown.
    ///
    /// Its own id rather than `creature_count`, which already means "how many
    /// creatures are on the roster" on the gallery share event. Property names
    /// are global, so reusing one would make a breakdown mix two unrelated
    /// quantities - and the question this answers is whether a choice converts
    /// better than a single take-it-or-leave-it, which needs the two apart.
    case morphChoiceCount      = "morph_choice_count"
    /// What a morph entry could offer to do when it was opened - `wearable`,
    /// `worn`, `other_species` or `no_tank`.
    ///
    /// The Wear button exists in exactly one of the four, so it is what makes
    /// `encyclopedia_wear_morph_tapped` divisible: pooling views that could
    /// never have converted understates the rate by however many people read a
    /// variety between tanks, which is most of them. Same job `can_raise_next`
    /// does on `species_detail_viewed`, with four answers instead of two because
    /// the three refusals have different fixes.
    case wearState             = "wear_state"
}

public enum AnalyticsScreen: String, Sendable {
    case onboarding
    case encyclopedia
    case paywall
    case themePicker         = "theme_picker"
    case themePickerJourney  = "theme_picker_journey"
    case themePickerSpecies  = "theme_picker_species"
    case themePickerNaming   = "theme_picker_naming"
    case morphOffer          = "morph_offer"
    case settings
    case feedback
    case waterLog            = "water_log"
    case waterReminders      = "water_reminders"
    case gallery             = "gallery"
    case galleryEntry        = "gallery_entry"
    case gallerySpeciesRoster = "gallery_species_roster"
    case speciesDetail       = "species_detail"
    case morphDetail         = "morph_detail"
    case tank                = "tank"
    case stats               = "stats"
    case watch               = "watch"
}

public struct AnalyticsEvent: Identifiable, Hashable, Sendable {
    public let id: AnalyticsEventId
    public let properties: [AnalyticsParameterId: AnalyticsValue]

    public init(
        id: AnalyticsEventId,
        properties: [AnalyticsParameterId: AnalyticsValue] = [:]
    ) {
        self.id = id
        self.properties = properties
    }
}

public enum AnalyticsCommand: Hashable, Sendable {
    case track(AnalyticsEvent)
    case screen(AnalyticsScreen)
    case identify(userId: String, traits: [String: AnalyticsValue] = [:])
    case reset
}
