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
    /// Emitted on every step change rather than on the button that caused one, because
    /// the tour moves from several places, some with no button behind them at all: the
    /// Health sheet resolving moves it on, and so does the back arrow, the other way.
    /// Count unique users per `step` for drop-off between stages.
    ///
    /// It carried `via` (`control` / `swipe`) while the tour was a paged `TabView`, whose
    /// swipe could cross a page without a control. The tour moves on controls alone now,
    /// so the property is retired, and rows recorded before then keep it.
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
    /// Forward on a page that shows something rather than asking for an answer, carrying
    /// `step`: Get started on the first page, Let's go on the meet page (which greets the
    /// named companion before the questions), and Continue on the how-it-helps and different
    /// pages. Get started carries `slides_seen` as well: how many of the first page's slides
    /// had been on its phone by then, the first included. Next on the widget page was one, as `step: surface`, until the placement page
    /// replaced that page with a question, whose Continue is `onboarding_question_answered`.
    ///
    /// **Continue on the plan page is one when it moves on** - to the commit page, on a new
    /// reader's path - as `step: plan`. It reports nothing of its own when it finishes the
    /// tour instead, in the Settings replay, since `onboarding_completed` says so. Rows from
    /// before the rating page have no `step: plan`, because the plan's Continue could only
    /// finish then. Rows naming `step: rating` are that page's Continue, on to the commit page,
    /// through 3.1.3: the page is retired, its ask moved onto the commit page's hold.
    case onboardingNextTapped              = "onboarding_next_tapped"
    // Retired with page one's Restore link; never reuse these event ids:
    // onboarding_restore_tapped, onboarding_restore_resolved.
    /// "Welcome back. Skip ahead", shown once StoreKit confirms the reader already pays.
    /// It takes the reader past Health and out of the tour.
    case onboardingSkipAheadTapped         = "onboarding_skip_ahead_tapped"
    /// A creature was chosen on the tour's companion page, by tapping its tank in the
    /// carousel (or activating it under VoiceOver) - the shape of `paywall_creature_chosen`.
    /// `chosen_species_id` names it and `position` is its 1-based place in the carousel's
    /// loop, which says whether a pick was the tank on screen at arrival or one scrolled
    /// to.
    ///
    /// Every change of mind fires one, and re-tapping the chosen tank fires nothing, so
    /// the last one before the reader moves on is the companion the tour keeps. That
    /// choice then rides the paywall the tour opens as `chosen_species_id`, from
    /// `paywall_viewed` on.
    case onboardingCompanionChosen         = "onboarding_companion_chosen"
    /// Continue on the tour's naming page, which keeps the name the reader gave their
    /// companion. `used_suggestion` says whether that name is the one the empty field
    /// suggested: the share of readers who take the suggestion rather than a name of their
    /// own. It carried `renamed` while the field opened filled in with the species' name,
    /// which is retired with that prefill.
    ///
    /// **The name itself never leaves the device**: it is the reader's own text. Continue
    /// on a later visit to the page reports again, as a question page's does - each is an
    /// answer kept.
    case onboardingCompanionNamed          = "onboarding_companion_named"
    /// The reader's own companion answered a tap: on the naming page, out of its tank at the
    /// stage the carousel drew it; on the meet page, at its first growth stage or whichever one
    /// the bar under it has been dragged to, which its stage says. Rows naming
    /// `step: rating` are the rating page's, grown up, through 3.1.3. The pages' creatures float
    /// and react the way the tank's do, and this is what says
    /// whether anyone plays with them before they have a tank of their own.
    /// The first page's betta sent it too, as `step: concept`, until the drawn iPhone replaced
    /// it; rows from later releases have no `step: concept`.
    ///
    /// Carries `step` (which page), `species_id`, and the stage as both `creature_stage`
    /// and `creature_stage_index`, the shape `tank_creature_tapped` carries. A tap on a
    /// creature already mid-reaction still counts, as it does in the tank: the reaction is
    /// dropped, the touch was not.
    case onboardingCreatureTapped          = "onboarding_creature_tapped"
    /// The double-tap counterpart. Its own id rather than a `gesture` property, matching the
    /// tank's split between `tank_creature_tapped` and `tank_creature_double_tapped`.
    case onboardingCreatureDoubleTapped    = "onboarding_creature_double_tapped"
    /// The reader's own companion took its last stage on the meet page, with `step: meet`,
    /// because they dragged the bar under it to the end: once a visit, however often they drag
    /// it back and up again. It carries the page and the creature context the touch events do.
    /// Read against the meet page's arrivals, it says who saw their companion grow up.
    ///
    /// The first page sent it as `step: concept` while it drew a betta growing up on the tank's
    /// steps bar - how many people were still there when that payoff came. The drawn iPhone
    /// that replaced the betta sends none, so rows from later releases have no `step: concept`.
    case onboardingCreatureGrown           = "onboarding_creature_grown"
    /// The meet page's bar was first dragged on a visit to the page - or swiped under
    /// VoiceOver, its drag's equivalent. Carries `step` and `species_id`: the companion
    /// being grown. Read against the meet page's arrivals, it says who tried the bar, as
    /// `onboarding_creature_grown { step: meet }` says who saw it through.
    case onboardingGrowthDragged           = "onboarding_growth_dragged"
    /// Share tapped on the optional introduction page after exploring growth. Reports the
    /// species only, never the companion's name, and does not claim a completed share.
    case onboardingCompanionShareTapped    = "onboarding_companion_share_tapped"
    /// The Health page's Continue started Apple's Health request. A second tap that lands while
    /// the request is still out presents nothing, so it records nothing.
    case onboardingHealthKitPrompted       = "onboarding_health_kit_prompted"
    case onboardingHealthKitResolved       = "onboarding_health_kit_resolved"
    case onboardingHealthKitFailed         = "onboarding_health_kit_failed"
    /// "Not now" on a screen offering the Health app: the Health page once Health has answered
    /// (access decided before the tour, or by the reader's own request earlier in this run and
    /// met again on the way back), or the plan page after it (`step: plan`, and `pace` on rows
    /// from 3.0.0's development builds, when it was the pace page). `step` says which, and has
    /// from the first row - neither had fired in production when the pace page arrived.
    case onboardingHealthKitSkipped        = "onboarding_health_kit_skipped"
    /// "Open Health" on the same two screens, carrying `step` for the same reason.
    case onboardingHealthKitSettingsOpened = "onboarding_health_kit_settings_opened"
    /// Go to Settings in the Health access guide that "Open Health" puts up, carrying `step`.
    /// "Open Health" opened the Health app until the guide arrived, so rows of
    /// `onboarding_health_kit_settings_opened` before it are trips to Health, and rows after it
    /// are opens of the guide; this is what counts a trip to Settings.
    case onboardingHealthGuideSettingsTapped = "onboarding_health_guide_settings_tapped"
    /// Steps became readable on a return to the tour, after it had offered the Health
    /// app: the reader went, turned Steps on and came back. The number the plan page's
    /// ask exists to raise - against `settings_opened` it says whether the route works,
    /// and against `resolved { granted: false }` how many who declined changed their
    /// mind. Carries `step`, the screen they came back to.
    case onboardingHealthKitRecovered      = "onboarding_health_kit_recovered"
    /// Continue on one of the tour's question pages, in place of `onboarding_next_tapped`.
    ///
    /// Carries `question` (the page's id) always, and `answer` only where that page's
    /// answers may leave the device. The answer is the chosen option's id, and a
    /// multiple-choice page's ids are joined by `,` in the order the page lists them. A
    /// page whose answers stay on the device - the reader's goals, their activity level -
    /// reports `question` alone, so its drop-off can still be read. It carried
    /// `answer_count` too, which is retired and never reused: a count of every option on
    /// the goal page names every goal, a weight goal included.
    case onboardingQuestionAnswered        = "onboarding_question_answered"
    /// Continue on the tour's reminders page, which presents Apple's notification prompt: the
    /// reader has just set a walk reminder on the page before, and the prompt is what lets it
    /// reach them. The ids of the notifications page the tour dropped are retired (below), and
    /// these are new rather than reused: that page asked for a push the app had stopped
    /// sending, and this one asks for the reminder the reader has just chosen.
    case onboardingRemindersPrompted       = "onboarding_reminders_prompted"
    /// What Apple's notification prompt answered: `granted`, and `error_code` on a request that
    /// threw, so a failure is never read as a reader who declined - the restore's shape. A grant
    /// is what sets the reminder.
    case onboardingRemindersResolved       = "onboarding_reminders_resolved"
    /// Continue on the reminders page with notifications already allowed, so no prompt was shown
    /// and the reminder was set at once: the third way to leave the page forwards, beside
    /// prompted/resolved and skipped, as `onboarding_health_kit_continued` is the Health page's.
    /// iOS keeps the permission across a delete-and-reinstall inside its grace window, which is
    /// who reaches this.
    case onboardingRemindersContinued      = "onboarding_reminders_continued"
    /// "Not now" on the reminders page, beside Open Settings: drawn only when notifications
    /// were declined before the page, when iOS will not show its prompt again. Leads on with
    /// nothing set.
    case onboardingRemindersSkipped        = "onboarding_reminders_skipped"
    /// "Open Settings" on the same page, which opens Pixfin's notification settings. The
    /// reader's return leads on, with the reminder set if notifications are on by then - which
    /// `onboarding_completed`'s `reminders_granted` says.
    case onboardingRemindersSettingsOpened = "onboarding_reminders_settings_opened"
    /// Continue on the onboarding weather page, which presented the system When In Use
    /// location prompt. Never carries a location: Pixfin only asks, it reads none here.
    case onboardingLocationPrompted        = "onboarding_location_prompted"
    /// What the location prompt answered: `granted`, and `error_code` on a request that could
    /// not be made at all (Location Services off for the whole device), so a failure is never
    /// read as a reader who declined - the reminders page's shape.
    case onboardingLocationResolved        = "onboarding_location_resolved"
    /// Continue on the weather page with location already allowed, so no prompt was shown:
    /// the way forward the Health and reminders pages call `continued`.
    case onboardingLocationContinued       = "onboarding_location_continued"
    /// "Not now" on the weather page, beside Open Settings: drawn only once iOS has declined
    /// location, before the page or in its prompt. Leads on with location off.
    case onboardingLocationSkipped         = "onboarding_location_skipped"
    /// "Open Settings" on the same page, which opens Pixfin's page in iOS Settings. A return
    /// with location allowed leads on, which `onboarding_completed`'s `location_granted` says.
    case onboardingLocationSettingsOpened  = "onboarding_location_settings_opened"
    /// Apple's rating dialog was asked for, a second after the reader's hold on the commit page
    /// completed - the page after the plan, before any price. At most once per run of the tour,
    /// and never when the reader tapped Let's go inside that second. Through 3.1.3 it was asked a
    /// second after a rating page of its own arrived, so rows from then were asked before the
    /// reader had done anything on the page. Carries `is_replay` alone, which is
    /// always false: the Settings replay never reaches the page.
    ///
    /// **Requested, never shown.** Apple says nothing about whether its dialog appeared - it
    /// shows it at most three times a year per app, not at all once the reader has turned
    /// in-app rating requests off, and never in TestFlight - and a backgrounded app has no
    /// scene to present it in. So this counts the asks, and the result it exists to move is the
    /// ratings count in App Store Connect, week by week, before and after the release.
    case onboardingReviewRequested         = "onboarding_review_requested"
    /// The first press on the commit page's hold button - the tour's last page, where the
    /// reader holds a button down to fill their companion's tank before the price. Carries
    /// `is_replay` alone, which is always false: the Settings replay never reaches the page.
    /// Read against the page's arrivals, it says who tried the hold.
    case onboardingCommitStarted           = "onboarding_commit_started"
    /// The commit page's tank is full, once a page. Carries `attempts`, the presses it took,
    /// the one that filled it included, and 0 when it was filled through the hold button's
    /// default action, which VoiceOver, Switch Control, Voice Control and a keyboard use and
    /// which is not a press. Against `onboarding_commit_started`, many starts and few
    /// completions would mean the hold is too long.
    case onboardingCommitCompleted         = "onboarding_commit_completed"
    case onboardingCompleted               = "onboarding_completed"

    // Six ids retired with the hard paywall (2.4.0), and never to be reused -
    // older rows keep meaning what they meant:
    //
    //   encyclopedia_locked_section_tapped
    //   gallery_cap_banner_tapped
    //   gallery_free_cap_overlay_tapped
    //   stats_unlock_tapped
    //   morph_upsell_tapped
    //   tank_pill_premium_tapped   (never shipped; the crown had no tap event)
    //
    // Each named a freemium gate opening the paywall. There are no freemium
    // gates any more: `PremiumGate` makes the app all-or-nothing, so nothing
    // inside it is locked and nothing inside it sells. What replaced them is
    // three `paywall_viewed` entry points - `onboarding_completed`,
    // `launch_gate`, `new_tank_gate` - which name the moment the door shut
    // rather than the thing that was behind it.
    //
    // The `card` parameter went with `stats_unlock_tapped`; `theme`,
    // `species_id`, `variant_id` and `morph_entry_point` stay, because events
    // outside the paywall funnel still carry them.

    // Nine more ids retired with the tank-completion push and onboarding's
    // notifications page, on the same never-to-be-reused rule:
    //
    //   tank_completion_push_scheduled
    //   tank_completion_push_failed
    //   tank_completion_push_suppressed   (shipped one release; see below)
    //   onboarding_notifications_prompted
    //   onboarding_notifications_resolved
    //   onboarding_notifications_failed
    //   onboarding_notifications_skipped
    //   onboarding_notifications_settings_opened
    //   onboarding_notifications_continued
    //
    // The push is gone because it could only ever fire from a backgrounded
    // process, and the case it existed for - a tank finishing while the app is
    // dead - is the one iOS is least willing to relaunch for. It was never
    // observed arriving. A promise the app cannot keep is worse than no promise,
    // so the mechanism went rather than the measurement improving.
    //
    // `tank_completion_push_suppressed` is the shortest-lived id in the project:
    // it shipped in the release that added the authorization gate and was retired
    // in the next one. Read the handful of rows it produced as what they say -
    // a backgrounded completion that pushed nothing - and nothing more.
    //
    // Onboarding's notifications page went with it, and
    // `notifications_granted` went with `onboarding_completed`'s payload for the
    // same reason: reporting it at completion described something onboarding
    // did not do. The tour asks for the permission again on its reminders page,
    // for the walk reminder the reader has just set, under new ids
    // (`onboarding_reminders_*`) and a new completion property
    // (`reminders_granted`) rather than these.

    // Five more ids and a screen retired with the Stats sheet (3.0.0), when the
    // Progress tab replaced it, on the same never-to-be-reused rule:
    //
    //   stats_viewed
    //   stats_share_tapped
    //   stats_connect_health_viewed
    //   stats_connect_health_tapped
    //   tank_pill_days_tapped      (the Stats pill; the Swift case was `tankPillStatsTapped`)
    //   $screen: stats
    //
    // Replaced by `progress_*` ids and `$screen: progress`, rather than renamed
    // onto them, although most count what they counted before. A tab is visited far
    // more often than a sheet behind an unlabelled pill was ever opened - 24 of 79
    // people who opened a tank reached the sheet in the 60 days before the tab - so
    // the two histories must not be read as one series.

    // Three more ids retired with the last locks inside the app (3.0.0), on the same
    // never-to-be-reused rule:
    //
    //   theme_picker_locked
    //   theme_picker_journey_locked
    //   gallery_locked_biome_tapped
    //
    // Each was a tap on a paid theme, scene or Gallery biome that a free user could not
    // open. After the hard paywall those locks drew only in the seconds on a fresh
    // install before StoreKit answered; they are gone rather than kept for that window,
    // so every card and cell opens for anyone who can see it. `free_cap_applies`, the
    // free gallery cap's flag on `gallery_viewed`, retired with them.

    // MARK: Encyclopedia
    case encyclopediaCatalogViewed         = "encyclopedia_catalog_viewed"
    case encyclopediaSpeciesTapped         = "encyclopedia_species_tapped"

    // MARK: HealthSync
    case healthSyncAuthorizationChanged    = "health_sync_authorization_changed"
    case healthSyncObservationStarted      = "health_sync_observation_started"

    // MARK: Progression
    case progressionCreatureAdvanced       = "progression_creature_advanced"
    case progressionTankCompleted          = "progression_tank_completed"

    // MARK: Subscription diagnostics
    case subscriptionCheckStarted          = "subscription_check_started"
    case subscriptionCheckResolved         = "subscription_check_resolved"
    case subscriptionCheckDelivered        = "subscription_check_delivered"
    /// A policy decision, not a screen impression. Compare a requested gate
    /// with `paywall_viewed` to find covers that never loaded.
    case paywallGateDecision               = "paywall_gate_decision"

    // MARK: Paywall
    case paywallViewed                     = "paywall_viewed"
    /// A plan card was picked, carrying `plan`. A tap on the card already picked is not a
    /// pick and records nothing, as the carousel's creature does; rows from 2.3.0 and
    /// earlier count those taps too, so read per-plan counts across the change with care.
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
    /// Apple's offer-code sheet was asked for: "Have a code? Redeem it" under the carousel's
    /// Continue on the new-tank gate, "Redeem a code" in the walk page's small print, and the
    /// same link under the standard sheet's purchase button. Carries the funnel like every
    /// step, plus `step` on the guided flow (`value` or `walk`), which is what separates the
    /// carousel's link from the walk page's.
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
    case paywallPricesLoaded               = "paywall_prices_loaded"
    /// The retry under the plan rows. Only reachable while the fetch has failed,
    /// and guarded on that, so it never counts a no-op.
    case paywallPricesRetryTapped          = "paywall_prices_retry_tapped"
    /// The special offer went up: a cancel at Apple's payment sheet, from either plan, was
    /// answered with the yearly plan at its discounted price, over the whole paywall. From
    /// 3.1.3 it fires on the gift's "Open my gift" (`paywall_gift_opened`), the offer being
    /// behind the gift; rows before fired beside `paywall_purchase_cancelled`. On every
    /// opening - the offer is not a one-off - so a presentation can report it more than once.
    /// `plan` is the plan cancelled from.
    ///
    /// Claiming the offer reports as the funnel's own purchase steps, with
    /// `plan: yearly_discount`: `paywall_subscribe_tapped`, then the purchase's outcome.
    case paywallSpecialOfferShown          = "paywall_special_offer_shown"
    /// The gift, "We have a gift for you", over the whole paywall after a genuine cancel at
    /// Apple's payment sheet. Fires beside `paywall_purchase_cancelled`, never instead of it,
    /// and on every such cancel. `plan` is the plan cancelled from.
    case paywallGiftShown                  = "paywall_gift_shown"
    /// The gift's "Open my gift": the special offer rises over it.
    case paywallGiftOpened                 = "paywall_gift_opened"
    /// The gift's close button, back to the prices.
    case paywallGiftClosed                 = "paywall_gift_closed"
    /// The offer's close button, back to the prices. The offer is the other outcome a shown
    /// offer is weighed against, beside a purchase of it.
    case paywallSpecialOfferClosed         = "paywall_special_offer_closed"
    // `paywall_recovery_shown` and `paywall_recovery_accepted` are retired (3.0.0), on the
    // never-to-be-reused rule: they measured the offer of the monthly plan that took the
    // prices page's timeline slot once, after a cancel from yearly. The special offer
    // replaced it. Rows recorded before keep them.
    /// A page of the guided paywall came on screen, by its button or by the back
    /// arrow. `paywall_viewed` covers the opening page; this reports the arrivals
    /// after it, with `step` naming the page (`value`, `showcase`, `reminder`, `plans`;
    /// `walk` on rows before 2026-11-14, when the walk page was folded into the showcase) and
    /// `direction` saying which way the reader moved (`forward` or `back`). Rows
    /// from builds before the walk page carry no `direction`: the pages were swiped
    /// between then, and a swipe could go either way without saying which. Rows from
    /// the 3.0.0 TestFlight builds also name `trial_offer` and `trial_reminder`,
    /// two pages between the walk page and the prices that went before release;
    /// the values are retired and never reused.
    case paywallStepViewed                 = "paywall_step_viewed"
    /// A scene of the guided paywall's showcase started - cutting in with its sentence over its
    /// picture - with `scene` naming it (frozen ids: `teaser`, the opening on the grown
    /// companion, since 2026-11-14; `grows_with_steps`, `daily_goal`, `plan_target`, `sky`,
    /// `home_screen`, `wrist`, `reminder`, `outcome`, the last, the reader's plan ending on the
    /// free trial's offer; `grown_up`, the completed-screen scene before it, is retired and never
    /// reused), `position` its 1-based place in this reader's run of scenes (the sky is
    /// only a weather reader's, so the same scene can sit at different positions), `direction`
    /// whether the reader moved on (`forward`) or tapped back (`back`), and `trigger` whether
    /// the video played on by itself (`autoplay`) or the reader tapped (`tap`). The showcase's
    /// drop-off curve: the forward arrivals by position. A scene is reported each time it
    /// starts - after a tap back, and again when the app comes back to the foreground on it -
    /// so a curve counts a reader once per scene. Nothing of what the sentence said rides it:
    /// the reader's goal and days are HealthKit-derived.
    case paywallShowcaseSceneViewed        = "paywall_showcase_scene_viewed"
    /// A day was picked on the guided paywall's reminder page (`step: reminder`), "When should
    /// we remind you before your trial ends?": `days_before` is 2 or 3. Every change of mind
    /// fires one; re-picking the day already picked fires nothing. Never the date it names.
    case paywallReminderDayChosen          = "paywall_reminder_day_chosen"
    /// "Try 14 days for free" on the reminder page, which reads the notification permission
    /// and moves on to the prices; it buys nothing. `days_before` is the day picked: 2, the
    /// preselected one, unless the reader changed it.
    case paywallReminderContinueTapped     = "paywall_reminder_continue_tapped"
    /// The system notification prompt the reminder page's button put up was answered:
    /// `granted`. The page moves on to the prices either way.
    case paywallNotificationsAuthResolved  = "paywall_notifications_auth_resolved"
    /// The reminder page's button found notifications declined before, and put up the friendly
    /// word that the reminder needs them, with Open Settings and Not now.
    case paywallNotificationsOffShown      = "paywall_notifications_off_shown"
    /// Open Settings on that word. A later `paywall_reminder_continue_tapped` that moves on
    /// without it going up again is a reader who turned notifications on.
    case paywallNotificationsOpenSettingsTapped = "paywall_notifications_open_settings_tapped"
    /// A purchase that started the yearly plan's free trial queued the reminder the reminder
    /// page asked about, for `days_before` days before the trial ends. `authorized` says whether
    /// notifications were allowed when it was queued, which is whether it will actually show: a
    /// request is queued for a declined app all the same, and nothing ever appears. Read against
    /// `paywall_purchase_succeeded` on the yearly plan, it is how many free trials the reminder
    /// can reach. Carries the funnel like every event the paywall sends. Never the time it is
    /// due or the name it says: the time is the reader's walk time, which never leaves the
    /// device, and the name is their own text.
    ///
    /// Its own id rather than the retired `trial_reminder_scheduled`, which counted the fixed
    /// reminder of the free week, two days before its end, from builds before 2026-10-25.
    case trialReminderQueued               = "trial_reminder_queued"
    /// A creature was chosen on the new-tank gate's carousel, by tapping its tank
    /// (or activating it under VoiceOver): the one paywall that opens on it, since
    /// every other follows the tour, which asked on its own page. `chosen_species_id`
    /// names it and `position` is its 1-based place in the carousel's loop, which
    /// is what says whether a pick was the tank on screen at arrival or one
    /// scrolled to.
    ///
    /// Every change of mind fires one; re-tapping the chosen tank fires nothing.
    /// From the first choice on, every later step of the funnel carries
    /// `chosen_species_id` too, so the question the choice exists for - do people
    /// who pick someone convert more than people who do not - is a split of the
    /// funnel rather than a join.
    ///
    /// Rows from builds before the walk page carry `launch_gate` too: the carousel
    /// opened every gate then, and the paywall a tour opened after choosing nobody.
    case paywallCreatureChosen             = "paywall_creature_chosen"
    // `paywall_benefit_viewed` is retired (3.0.0), on the never-to-be-reused rule: the
    // prices page's benefit rows it counted went when the prices became Brainrot's two plan
    // cards under a wall of every creature. Rows recorded before keep it, with its `benefit`
    // and `position`.

    // MARK: Settings
    case settingsViewed                    = "settings_viewed"

    // Seven ids retired with Settings' subscription block (3.0.0), on the same
    // never-to-be-reused rule:
    //
    //   settings_subscription_tapped
    //   settings_restore_tapped
    //   settings_restore_succeeded
    //   settings_restore_empty
    //   settings_restore_cancelled
    //   settings_restore_failed
    //   settings_redeem_code_tapped
    //
    // Settings opened on a Pixfin Premium card, with Restore purchases and Redeem a
    // code under it. The hard paywall is now the one place the app sells or restores,
    // and a subscription is managed in Apple's own settings, so the block went whole.
    // `settings_subscription_tapped` was the app's only cancel-intent signal: a
    // subscriber opening Apple's manage sheet from the card. Nothing replaces it, since
    // nothing in the app can see that sheet opened from iOS Settings.

    case settingsLocationTapped            = "settings_location_tapped"
    case settingsHealthKitTapped           = "settings_health_kit_tapped"
    case settingsHealthKitResolved         = "settings_health_kit_resolved"
    /// Go to Settings in the Health access guide the Apple Health row puts up while steps
    /// cannot be read. Read over `settings_health_kit_tapped` with `granted: false`.
    case settingsHealthGuideSettingsTapped = "settings_health_guide_settings_tapped"
    case settingsNotificationsTapped       = "settings_notifications_tapped"

    // One id retired with the Help section's "How to add a widget" row, on the same
    // never-to-be-reused rule:
    //
    //   settings_widget_guide_tapped
    //
    // The Widgets section at the top of Settings opens the same how-to, from "How to add"
    // beside its header and from its widgets, and counts each on an id of its own below. A
    // count of Settings' doors to the how-to across the change reads the retired id before it
    // and the two below after it.

    /// "How to add" beside the Widgets header at the top of Settings, which opens the widget
    /// how-to.
    case settingsWidgetsHowToAddTapped     = "settings_widgets_how_to_add_tapped"
    /// One of the widgets drawn at the top of Settings tapped, which opens the how-to as well:
    /// nothing inside an app can put a widget on the Home Screen. Carries `family`
    /// (`system_small` / `system_medium`), the size the reader reached for. Its denominator is
    /// `settings_viewed`, since the widgets are on screen whenever Settings is.
    case settingsWidgetPreviewTapped       = "settings_widget_preview_tapped"
    case settingsAppearanceChanged         = "settings_appearance_changed"
    case settingsLanguageTapped            = "settings_language_tapped"
    case settingsSoundToggled              = "settings_sound_toggled"
    case settingsWeatherToggled            = "settings_weather_toggled"
    case settingsWeatherLocationResolved   = "settings_weather_location_resolved"
    case settingsWeatherBlockedByJourney   = "settings_weather_blocked_by_journey"
    case settingsNotificationsResolved     = "settings_notifications_resolved"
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
    case themePickerContinued              = "theme_picker_continued"
    /// Continue tapped on the theme step with nothing chosen.
    ///
    /// The price of dropping the preselection, made countable. The step used to open on
    /// the first non-premium theme so Continue was reachable in one tap; it now demands a
    /// choice, and this is the only thing that says what that costs. Read it against
    /// `theme_picker_viewed`.
    case themePickerContinueBlocked        = "theme_picker_continue_blocked"
    case themePickerJourneyViewed          = "theme_picker_journey_viewed"
    case themePickerJourneySelected        = "theme_picker_journey_selected"
    case themePickerJourneyContinued       = "theme_picker_journey_continued"
    /// Continue tapped on the scene step with nothing chosen. The theme step's own blocked
    /// event has the reasoning; this one also carries `theme`, because that is the one thing
    /// already decided when it fires and scene rosters differ in size - three journeys to
    /// choose from is a different ask from eight.
    case themePickerJourneyContinueBlocked = "theme_picker_journey_continue_blocked"
    case themePickerSpeciesViewed          = "theme_picker_species_viewed"
    case themePickerSpeciesSelected        = "theme_picker_species_selected"
    case themePickerSpeciesContinued       = "theme_picker_species_continued"
    /// Continue tapped on the creature step with nothing chosen. The theme step's own blocked
    /// event has the reasoning; this one carries `journey` like every other event on that step,
    /// since the scene is what the reader is looking at while they choose.
    case themePickerSpeciesContinueBlocked = "theme_picker_species_continue_blocked"
    case themePickerNamingViewed           = "theme_picker_naming_viewed"
    /// Start tank on the naming step, which keeps the name and starts the tank. Carries
    /// `used_suggestion`: whether the name typed is the one the empty field suggested.
    case themePickerConfirmed              = "theme_picker_confirmed"
    /// Start tank refused on the naming step for a blank name - tapped, or reached through
    /// the colour-morph sheet's Raise this one, which confirms the step on the reader's
    /// behalf. The naming step's own version of the pickers' blocked events, for the same
    /// reason: the field used to open filled in with the species' name, so Start tank was
    /// one tap, and it now waits for a name to be typed. Read it against
    /// `theme_picker_naming_viewed`. Carries `variant_id` when a morph has been chosen,
    /// which is how a refusal through the morph sheet shows up.
    case themePickerConfirmBlocked         = "theme_picker_confirm_blocked"

    // MARK: Morph
    //
    // **Five purchase ids were retired here (2.4.0), never to be reused** -
    // older rows keep meaning what they meant:
    //
    //   morph_purchase_tapped
    //   morph_purchase_succeeded
    //   morph_purchase_cancelled
    //   morph_purchase_pending
    //   morph_purchase_failed
    //
    // The morph was a $0.99 consumable for a free user and free with a
    // subscription; the hard paywall removed the tier that distinction
    // described, so it is free to anyone who can open the app and there is
    // nothing to sell. **Not one of the five ever fired in production** - no
    // Buy tap was recorded in the app's history - so nothing is lost by their
    // going. `has_credit` retired with them.
    //
    // What is left is a chooser's funnel: `viewed` and `opened` are the
    // denominators, `variant_selected` is what people actually look at,
    // `declined` gives it a shape, and `applied` is the only one that says a
    // tank actually carries a morph.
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
    case morphViewed                       = "morph_viewed"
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
    /// **It now always matches the `morph_opened` it seats a beat later,
    /// and rows recorded before 2.4.0 do not.** Over a tank the sheet's strip
    /// always carries the way back, so it can always open on "none of these" -
    /// which is what the creature wears on a canonical tank. Before that the
    /// way back appeared only once a tank had owned a morph, so a tank that
    /// never had one opened the sheet on its first variety while this carried
    /// nothing. A join across the change has to allow for the disagreement.
    ///
    /// Carries the tank too, which the rest of the funnel between here and
    /// `morph_applied` does not: those events come from `Morph`, a leaf
    /// that knows nothing about tanks, while this one is emitted from a target
    /// holding one. Without it the tank surface had a terminal step that splits
    /// by `tank_ordinal` and a denominator that did not.
    case morphButtonTapped                 = "morph_button_tapped"
    case morphOpened                       = "morph_opened"
    /// The selector strip moved onto a variety - the only record of what anyone
    /// actually looks at.
    ///
    /// Without it the funnel saw exactly two morphs per sheet: the one it opened
    /// on, and the one that was bought. Everything considered in between was
    /// invisible, and a sheet browsed end to end and then closed reported
    /// interest in nothing at all - which is most opens, since the whole point
    /// of the strip is comparing varieties.
    ///
    /// **Read it against `morph_opened`'s own `variant_id`, never on its
    /// own.** The opening entry is on screen without a tap, so it is
    /// systematically under-counted here while every other variety can only
    /// arrive by one.
    case morphVariantSelected              = "morph_variant_selected"
    case morphDeclined                     = "morph_declined"
    /// A tank actually carries a morph. Fires at creation when one was picked
    /// in the new-tank flow, and again on a mid-tank apply, so its
    /// `morph_entry_point` is what separates the surfaces' conversion. Not
    /// `entry_point`, which is the paywall's property - a query written from an
    /// earlier version of this note would have read that one and found nothing.
    ///
    /// **`is_premium` is the cohort, not a statement about payment** - every
    /// morph is free to everyone who can reach the sheet. Under the hard
    /// paywall a `false` is somebody inside their grace, which is the one
    /// population worth splitting by while it drains, and the funnel heads
    /// carry it for the same reason so a rate's numerator and denominator
    /// split the same way. Rows before 2.4.0 read it as "was this paid for".
    case morphApplied                      = "morph_applied"
    /// A morph taken back off, leaving the species' own colouring. Its own id
    /// rather than a `morph_applied` carrying no morph: that event is the
    /// funnel's terminal step, and a change of mind is not a completion of it. `variant_id` is the morph that was removed, and the
    /// rest of the payload is `morph_applied`'s, `is_premium` included, so the
    /// two stay readable against each other.
    case morphReverted                     = "morph_reverted"

    // MARK: Tank
    case tankForecastOpened = "tank_forecast_opened"
    /// A tap on "Weather unavailable", sent once its retry resolves, carrying `succeeded`.
    /// Never a location, temperature or condition.
    case tankWeatherRetryTapped            = "tank_weather_retry_tapped"
    // `tank_controls_revealed` is retired: the quick pills stay visible. Never reuse it.
    case tankViewed                        = "tank_viewed"
    /// The completed tank's "Start a new tank" - the one remaining door into the new-tank
    /// flow, carrying `is_premium` like every step of the flow behind it: its denominator is
    /// `tank_viewed`, which splits by tier, and the flow's own first event cannot stand in,
    /// since the tab's root mount leads there too. The one where a bare count merged the
    /// most: both tiers finish tanks and come through it.
    ///
    /// **`tank_create_first_tapped` was the other and is retired**, with the empty state
    /// that fired it - a user with no tank now opens straight onto the theme step, so there
    /// is no tap between the tab and the flow to count. Never reuse the id; rows recorded
    /// before the retirement keep meaning what they meant.
    case tankStartNewTapped                = "tank_start_new_tapped"
    case tankCreatureTapped                = "tank_creature_tapped"
    case tankCreatureDoubleTapped          = "tank_creature_double_tapped"
    case tankCreatureLongPressed           = "tank_creature_long_pressed"
    /// The creature's name was tapped to open the detail sheet.
    case tankCreatureNameTapped            = "tank_creature_name_tapped"
    /// The Reminders pill on the active tank was tapped - the only door to the
    /// reminders schedule.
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
    /// Go to Settings in the Health access guide the prompt now opens, with the prompt's
    /// payload. Read over `tank_connect_health_tapped`: the share of guides that sent somebody
    /// to Settings.
    case tankHealthGuideSettingsTapped     = "tank_health_guide_settings_tapped"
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
    /// Carries `tank_id`, `tank_ordinal` and `day_number`, like the tap.
    case tankConnectHealthViewed           = "tank_connect_health_viewed"
    // Paired with `settingsSoundToggled` rather than named after the pill it
    // sits in: the same preference is flipped from two places, and the useful
    // read is on/off rate across both, with the id naming which surface did it.
    case tankSoundToggled                  = "tank_sound_toggled"
    case tankCreated                       = "tank_created"
    case tankArchivedToGallery             = "tank_archived_to_gallery"
    /// Apple's rating dialog was asked for as a tank completed: a first tank, after at least
    /// three active days. The second of Pixfin's two asks, after onboarding's
    /// (`onboarding_review_requested`), and the one a subscriber meets when their creature grows
    /// up. Carries `tank_id` and `tank_ordinal`.
    ///
    /// Declared long before it was sent: until onboarding's ask arrived nothing emitted it, so
    /// the only rating prompt there was went unmeasured. **Requested, never shown**, for the
    /// reasons its onboarding twin gives - and a completion landed off a background step
    /// delivery asks with no scene to present in, which the background gate drops with it.
    case tankReviewPromptRequested         = "tank_review_prompt_requested"
    case tankCompletionShareTapped         = "tank_completion_share_tapped"
    case tankProgressShareTapped           = "tank_progress_share_tapped"
    /// The day's walking goal, first seen met - the moment the creature loops and the
    /// phone buzzes under the steps bar. Once a day at most, and only in front of
    /// somebody: a goal met while the app was away is reported on the first look at it
    /// that day, never on a launch nobody opened.
    ///
    /// Carries `tank_id`, `tank_ordinal` and `day_number`, the connect prompt's shape, so
    /// "how many tank-days end with the goal met" divides by the days `tank_viewed`
    /// reports. **Never the goal or the step count:** both are measurements of the user
    /// read from Health, and neither may reach a third party, not even bucketed.
    case tankDailyWalkMet                  = "tank_daily_walk_met"
    /// The resubscribe banner came on screen: a subscriber who has switched renewal off - a
    /// free trial, a paid month or year, the discounted plan or an offer code's free period -
    /// is still inside the period they have. Counted per appearance of the banner, so read its
    /// taps against this rather than against `tank_viewed`. Carries `is_free_trial`, `plan` (the
    /// plan ending, absent for one this build does not know) and `days_left`.
    case tankResubscribeBannerViewed       = "tank_resubscribe_banner_viewed"
    /// The banner's Resubscribe button, which opens the special offer on its own: the paywall
    /// funnel follows with `entry_point: resubscribe_banner` and `presentation: special_offer`.
    /// The banner's impression's properties.
    case tankResubscribeBannerTapped       = "tank_resubscribe_banner_tapped"

    // MARK: WalkReminders
    //
    // These were water reminders until water stopped counting toward anything, and the
    // ids kept the water name through 3.0.0 so the history would not split. They were
    // renamed `walk_reminders_*` on 2026-11-01, the screen with them: rows before that
    // carry `water_reminders_*`, so a funnel spanning the change takes both names.
    // `push_kind` keeps `water_reminder` for a tap on a reminder an older build queued.

    /// The reminders screen's impression, carrying the schedule the user ARRIVED
    /// with. `walk_reminders_dismissed` reports what they leave with, and on its
    /// own that cannot separate a visit that changed something from one that
    /// looked and left: a returning user dismisses a non-empty schedule either
    /// way. The pair makes the visit's effect a subtraction rather than a walk
    /// back through the add / delete / toggle events between them.
    case walkRemindersViewed               = "walk_reminders_viewed"
    case walkRemindersAuthRequested        = "walk_reminders_auth_requested"
    case walkRemindersAuthResolved         = "walk_reminders_auth_resolved"
    case walkRemindersAuthFailed           = "walk_reminders_auth_failed"
    /// The card a declined permission draws in place of "Allow", which routes to iOS
    /// Settings because iOS will not show the prompt twice. Counted each time the card
    /// newly appears - on load, after declining the prompt, or on a return that finds
    /// notifications switched off - and never again while it stays up, so a trip to
    /// Settings that changed nothing is not a second impression. Carries the schedule
    /// pair: a non-zero `reminder_count` is somebody whose reminders were running and
    /// have been silently failing since, where zero is mostly a decline at the prompt.
    case walkRemindersOpenSettingsViewed   = "walk_reminders_open_settings_viewed"
    case walkRemindersOpenSettingsTapped   = "walk_reminders_open_settings_tapped"
    /// A return to the foreground that found the permission different from the one the
    /// sheet was showing, with `granted` the state it found. The outcome of the Settings
    /// route: `true` after `walk_reminders_open_settings_tapped` is a recovery, and
    /// the only event that can say the route works. Never the prompt's own answer -
    /// that is `walk_reminders_auth_resolved`, and the reducer refuses a read that
    /// could race it.
    case walkRemindersAuthChanged          = "walk_reminders_auth_changed"
    case walkRemindersAdded                = "walk_reminders_added"
    case walkRemindersTimeChanged          = "walk_reminders_time_changed"
    case walkRemindersToggled              = "walk_reminders_toggled"
    case walkRemindersDeleted              = "walk_reminders_deleted"
    case walkRemindersScheduleFailed       = "walk_reminders_schedule_failed"
    case walkRemindersDismissed            = "walk_reminders_dismissed"

    // MARK: Gallery
    case galleryViewed                     = "gallery_viewed"
    case galleryRecordTapped               = "gallery_record_tapped"
    case galleryShareTapped                = "gallery_share_tapped"
    case galleryRosterShareTapped   = "gallery_roster_share_tapped"
    case galleryBrowseSpeciesTapped        = "gallery_browse_species_tapped"
    /// A species cell in the collection grid. Carries whether that species had
    /// been raised, so the grid's two halves - filled slots and empty ones -
    /// can be told apart without joining against the roster.
    case gallerySpeciesTapped              = "gallery_species_tapped"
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

    // MARK: Progress
    /// The Progress tab appeared, with the standing tier: on its first load beside
    /// `$screen: progress`, and on every return to it, beside the `$screen` the app root
    /// announces for a tab coming back. So it counts visits, and the share of people with a
    /// `tank_viewed` who also have one of these is the tab's reach.
    case progressViewed                    = "progress_viewed"
    /// The share button in the tab's navigation bar, with the standing tier.
    case progressShareTapped               = "progress_share_tapped"
    /// A "Connect Apple Health" button on one of the tab's steps cards, which opens the
    /// Health app. Its denominator is `progress_connect_health_viewed`, and the two carry the
    /// same payload so they split the same way.
    ///
    /// Counted per tap, where the impression counts once per visit, so a second trip to the
    /// Health app in one visit counts again: taps over impressions is taps per prompted visit.
    case progressConnectHealthTapped       = "progress_connect_health_tapped"
    /// Go to Settings in the Health access guide the prompt now opens. Read over
    /// `progress_connect_health_tapped`.
    case progressHealthGuideSettingsTapped = "progress_health_guide_settings_tapped"
    /// The tab showed the connect-Health prompt - the tab's counterpart of
    /// `tank_connect_health_viewed`, and for the same reason: `progress_viewed` cannot say the
    /// prompt was up, because the tab reports itself from its load and the steps check that
    /// decides whether the prompt is drawn comes back after that.
    ///
    /// **Once per visit, not once per appearance**, which is where it parts from the tank's.
    /// The tank's impression can afford appearances because `tank_id` dedupes them; nothing on
    /// this tab could. It fires the first time the prompt is in front of someone during a
    /// visit: when the steps check (or a failed steps read) puts it up, or on a return to the
    /// tab while it is already up. A return from the Health app with steps still off is the
    /// same visit, and counts nothing. One impression however many cards draw the prompt.
    case progressConnectHealthViewed       = "progress_connect_health_viewed"
    /// Your steps' week menu moved to another week, carrying `weeks_ago`, the week it landed on:
    /// `0` this week, up to `3`. Whether anyone looks back past this week at all is the question,
    /// so it counts moves, never the week's steps - those are Health's, and stay on the device.
    case progressStepsWeekChanged          = "progress_steps_week_changed"
    /// Activity level's info button opened its sheet: the bands, their ranges and the paper they
    /// come from. No properties. The reader's band, and the plan's, are measurements of them read
    /// from Health, so neither rides it, and nothing else about the tap is worth splitting by.
    /// Opens over the tab's visits (`progress_viewed`) say whether anyone wonders what the bands are.
    case progressActivityLevelInfoOpened   = "progress_activity_level_info_opened"
    /// A card on the tab was half on screen for the first time in a visit, carrying
    /// `progress_card`, the card, `position`, its place among the cards drawn then, and
    /// `is_premium`. How far down the tab a visit reaches, so whether ten cards are too many is
    /// answered with numbers before any of them moves.
    ///
    /// **Once per card per visit**, the visits `progress_viewed` counts: a card's reports over
    /// `progress_viewed` in the same period is the share of visits that reached it. A return to the
    /// tab reports the cards already on screen at once, whether or not the scroll view says so
    /// again. Read it by `progress_card`, never by raw `position` across releases: three cards are
    /// drawn only sometimes, so positions move.
    ///
    /// Nothing about what the card says: its numbers are Health measurements of the reader.
    case progressCardViewed                = "progress_card_viewed"

    // MARK: Notifications
    /// A notification was TAPPED - the half of the re-engagement loop that
    /// scheduling alone cannot report.
    ///
    /// `push_kind` identifies walk reminders, historical water reminders, or an unknown
    /// notification. All taps open the tank. Historical trial-reminder and milestone
    /// rows retain their meaning; those notifications are no longer scheduled.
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
    /// Two paths are real and must survive, which is why this is an allowlist and
    /// not a blanket drop:
    ///
    /// 1. **Growth off a step delivery.** The creature genuinely advanced, the bar
    ///    genuinely filled and the tank genuinely archived. `tankArchivedToGallery`
    ///    is the canonical completion step - drop it and the finished tank's
    ///    identity is gone, with nothing able to report it afterwards.
    ///
    ///    This is now the only reason a *completion* survives the gate. The three
    ///    completion-push events used to be reason 2, background-only by
    ///    construction; they went with the push itself.
    /// 2. **An offer code redeemed outside the app.** A code entered in the App Store
    ///    or through a redemption link while Pixfin was closed is handed to the
    ///    transaction listener on the next launch, and that launch can be a background
    ///    relaunch. The listener finishes the transaction there, so it is never
    ///    delivered again: dropping the event loses the redemption for good.
    ///
    /// One event is decided per instance rather than here: `paywall_gate_decision`
    /// leaves the background only when the gate asked for a paywall. That is the
    /// case its diagnostics exist for - a paywall requested out of sight that the
    /// user never meets on the next open - while `waiting` and `allowed` from a
    /// launch nobody opened are noise. `AnalyticsEvent.isDeliverableInBackground`
    /// carries that rule.
    ///
    /// The watch's own events are not listed: `WatchUI` emits them on the watch,
    /// where the gate never applies at all - watchOS suspends the app when the wrist
    /// drops, so a running reducer already implies someone is looking.
    ///
    /// `default` is `false`, so a new event is gated until someone decides
    /// otherwise. That is the safe direction - a new event wrongly gated is missing
    /// data in one place, where a new event wrongly sent is the noise this exists to
    /// remove - but it does mean the membership is a decision rather than something
    /// derivable. `AnalyticsBackgroundDeliveryTests` pins the exact set so widening
    /// it is deliberate.
    public var isDeliverableInBackground: Bool {
        switch self {
        // 1. Growth off a HealthKit step delivery - the whole cascade, because a
        //    completion reported without the beats that produced it leaves a
        //    funnel with a hole exactly where the background completions are.
        //    Steps are the only thing that grows the creature, and they arrive
        //    in the background as often as not.
        case .progressionCreatureAdvanced,
             .progressionTankCompleted,
             .tankArchivedToGallery:
            return true

        // 2. A code redeemed while the app was closed, first seen by a background
        //    relaunch that finishes its transaction on the spot.
        case .offerCodeRedeemed:
            return true

        // The subscription check's own three events are NOT here: the reconcile
        // starts on every launch, so every HealthKit or watch relaunch sent all
        // three, and they buried the dashboard in launches nobody opened. The one
        // gate diagnostic worth keeping from the background is a paywall asked for,
        // and that depends on a property - see `AnalyticsEvent.isDeliverableInBackground`.
        default:
            return false
        }
    }
}


public enum AnalyticsParameterId: String, Sendable {
    case elapsedMs             = "elapsed_ms"
    case entitlementResolved   = "entitlement_resolved"
    case gateDecision          = "gate_decision"
    case tankStatus            = "tank_status"
    case selectedTab           = "selected_tab"
    case productCount          = "product_count"
    case failureReason         = "failure_reason"
    case errorDomain           = "error_domain"
    case errorNumber           = "error_number"
    /// The changelog version an auto-presented What's New sheet was opened *from*.
    case fromVersion                = "from_version"
    case step                  = "step"
    /// Which shape of a screen an event came from, where one reducer drives two -
    /// today the paywall's `standard` sheet against its `guided` two-page flow.
    /// They are the same content reached in different frames of mind, so an event
    /// that fires on either is uninterpretable summed across them.
    ///
    /// On the paywall it rides every funnel step, the dismissal included: a conversion
    /// rate needs its numerator and its denominator split the same way.
    case presentation          = "presentation"
    // `benefit` is retired and never to be reused - PostHog properties are global, and older
    // `paywall_benefit_viewed` rows keep it. It named the prices page's benefit row an event
    // was about, until those rows went in 3.0.0.
    /// Where the thing sat in the list it was drawn in, 1-based. Carried beside
    /// an id rather than inferred from it, so a query needs no hardcoded copy of an
    /// order that changes.
    case position              = "position"
    /// Whether an onboarding event came from the Settings replay rather than the
    /// first-launch run. Both emit the identical event stream, so without this
    /// `onboarding_completed` can exceed installs, a replaying user is counted
    /// twice at every funnel stage, and the completion's permission booleans read
    /// as onboarding's own outcome when a replay only reports whatever the app
    /// holds by then. Every onboarding event carries it.
    case isReplay              = "is_replay"
    /// Which way the onboarding tour, or the guided paywall, moved to reach a step:
    /// `forward`, or `back` on the back arrow. An arrival from behind is not a funnel
    /// stage. Absent on the arrival that opens the tour, which has no previous step to
    /// have come from; the paywall's opening page reports `paywall_viewed` instead.
    case direction             = "direction"
    /// The showcase scene an event is about, by its frozen id, on
    /// `paywall_showcase_scene_viewed`.
    case scene                 = "scene"
    /// What moved the guided paywall's showcase on to a scene: `autoplay`, the video playing
    /// on by itself, or `tap`, the reader tapping the stage to skip.
    case trigger               = "trigger"
    // `via` is retired and never to be reused - PostHog properties are global, and older
    // `onboarding_step_viewed` rows keep it. It said whether a control or a swipe moved the
    // onboarding pager, because a swipe could cross the Health page with Apple's sheet
    // never shown. The tour is no longer a pager and moves on controls alone.
    /// The onboarding page a question was asked on, snake_case (`goal`, `other_apps`), on
    /// `onboarding_question_answered`.
    case question              = "question"
    /// The option a reader chose on an onboarding question, by its id; on a page that
    /// takes several, the ids in the page's order joined by `,`. Absent on a page whose
    /// answers stay on the device.
    case answer                = "answer"
    /// How many presses on the onboarding commit page's hold button it took to fill the tank,
    /// the one that filled it included, on `onboarding_commit_completed`; 0 for a tank filled
    /// through the button's default action, which is not a press.
    case attempts              = "attempts"
    /// How many of the onboarding tour's first-page slides had been on its phone by Get started,
    /// the first included and a slide seen twice counted once - 1 to 3, on
    /// `onboarding_next_tapped { step: concept }`. Whether anybody watches the phone turn before
    /// moving on.
    case slidesSeen            = "slides_seen"
    // `restored` is retired with onboarding_restore_resolved and must not be reused.
    // `renamed` is retired and never to be reused - PostHog properties are global, and older
    // `onboarding_companion_named` rows keep it. It said whether the name kept on the tour's
    // naming page differed from the species' own, which the field opened filled in with. The
    // field opens empty now, so every name kept is typed.
    /// Whether a name kept is the one its empty field suggested, typed out (any case, accents
    /// or width), on `onboarding_companion_named` and `theme_picker_confirmed`. Whether the
    /// suggestions are names people keep. Never the name itself.
    case usedSuggestion        = "used_suggestion"
    case granted               = "granted"
    /// Whether notifications were allowed when the trial reminder was queued, on
    /// `trial_reminder_queued` (and the retired `trial_reminder_scheduled` before it, with the
    /// same meaning). Not `granted`, which answers a permission prompt: nothing is asked there,
    /// the standing state is only read.
    case authorized            = "authorized"
    case enabled               = "enabled"
    /// Whether the tank impression actually displays the weather sky.
    case hasSky                = "has_sky"
    /// Whether that sky is the neutral "Weather unavailable" one, after a failed fetch.
    case weatherUnavailable    = "weather_unavailable"
    /// Whether a weather retry tap ended with a forecast, on `tank_weather_retry_tapped`.
    case succeeded             = "succeeded"
    /// The standing state of the ambient-soundscape preference, as reported by
    /// a view event. Deliberately not the `enabled` above: that one is the state
    /// a *toggle tap* lands on, and PostHog properties are global across events,
    /// so one key meaning two things would be a mixed column.
    case soundEnabled          = "sound_enabled"
    case mode                  = "mode"
    case healthKitGranted      = "health_kit_granted"
    /// Whether the onboarding tour's reminders page left notifications allowed, with the
    /// reader's walk reminder set, on `onboarding_completed`. Absent when the page was not left
    /// in that run of the tour - "It changes day to day" chosen, the Settings replay, a
    /// returning subscriber - since the tour did not touch the permission then, the reason
    /// `notifications_granted` was retired.
    case remindersGranted      = "reminders_granted"
    /// Whether the onboarding tour's weather page left location allowed (When In Use), on
    /// `onboarding_completed`. Absent when that run of the tour did not leave the page - a
    /// returning subscriber, or a tour closed before it. Never a location, a city or anything
    /// read from the weather.
    case locationGranted       = "location_granted"
    /// A tank theme, kebab-case (`SpeciesTheme.analyticsName`). On `tank_created` /
    /// `tank_archived_to_gallery` it is the biome the tank IS, and on the new-tank flow's
    /// and the Gallery's taps the biome tapped. Rows recorded before the hard paywall
    /// also carry it on the retired locked-tap events and the `paywall_*` funnel, where it
    /// named the paid biome that GATED the user.
    case theme                 = "theme"
    case speciesId             = "species_id"
    /// The creature a reader chose, on the tour's companion page or the guided
    /// paywall's first page. On `onboarding_companion_chosen` and
    /// `paywall_creature_chosen`, and on every later `paywall_*` event of the same
    /// presentation once a choice exists - from `paywall_viewed` on for the paywall a
    /// tour that chose opens - and absent before one.
    ///
    /// Its own name rather than `species_id`, which on the paywall funnel means the
    /// creature that *gated* the user in the rows recorded before the hard paywall -
    /// so one breakdown never mixes the two.
    case chosenSpeciesId       = "chosen_species_id"
    /// Where the reader told the onboarding tour they heard about Pixfin, by the source
    /// page's option id (`app_store`, `web_search`, `x`, `facebook`, `instagram`, `tiktok`,
    /// `ai`, `friend`, `other`). On `onboarding_completed` and every `paywall_*` event, including
    /// dismissal at any gate. The property is absent when the tour never asked, since an
    /// empty source would read as a channel of its own.
    ///
    /// The only per-reader channel data there is: no attribution SDK, and analytics
    /// keeps no person profiles, so an answer given once reaches the events a channel's
    /// conversion rate is read from only by riding on them. Its own name rather than
    /// `answer`, which `onboarding_question_answered` uses for every question.
    case acquisitionSource     = "acquisition_source"
    case journeyId             = "journey_id"
    /// Why the hard paywall is up - one of the three `PaywallEntryPoint` cases, each the
    /// moment the door closed: `onboarding_completed`, `launch_gate` or `new_tank_gate`.
    /// Nothing inside the app opens a paywall, so there is no surface left to name.
    ///
    /// Rows recorded before the hard paywall carry the thirteen freemium entry points
    /// instead, most of them a tap on something locked (a theme, a journey, a Gallery
    /// biome, an Encyclopedia section, a Stats card, the free gallery cap).
    case entryPoint            = "entry_point"
    /// Correlation key stitching one tank's whole life together — created →
    /// logged → advanced → completed → archived → shared. `tank_ordinal` is
    /// per-person stable and nearly serves, but it isn't on every tank-scoped
    /// event and it collides across people; the id doesn't.
    case tankId                = "tank_id"
    /// The standing subscription tier of whoever is looking, on the events that
    /// report a *state* rather than a purchase.
    ///
    /// Under the hard paywall it reports the cohort: nobody reaches the app
    /// without a subscription except somebody inside their grace, seeing out the
    /// tank they were already running, so `is_premium: false` on `tank_viewed` is
    /// that population. Rows from before the hard paywall read it as the free
    /// tier, and on `tank_viewed` as the Premium crown pill's denominator.
    ///
    /// **Never on a purchase event**, where it is a tautology dressed as a
    /// segment: a succeeded purchase is premium by definition, and every paywall
    /// entry point is gated on *not* being premium, so both readings are
    /// constant. It rode `paywall_purchase_succeeded` until that was noticed,
    /// which also made one global property name mean two different things.
    ///
    /// On `morph_applied` / `morph_reverted` it is the same reading - the tier
    /// of whoever made the change - and it is not that tautology, because an
    /// apply is not a purchase. Nothing on the morph sheet is charged for either
    /// tier, so a `false` there is somebody inside their grace; rows from before
    /// the morph became free read it as "was this paid for".
    case isPremium             = "is_premium"
    case creatureCount         = "creature_count"
    case plan                  = "plan"
    /// Whether the subscription that is ending is a free period, on the resubscribe banner's
    /// events.
    case isFreeTrial           = "is_free_trial"
    /// Whole days left before the subscription that is ending runs out, on the resubscribe
    /// banner's events: 0 on its last day.
    case daysLeft              = "days_left"
    /// How many days before the free trial ends the reader asked to be reminded, on the
    /// paywall's reminder page's events and `trial_reminder_queued`: 2 or 3.
    case daysBefore            = "days_before"
    /// The reference name of a redeemed App Store offer, on `offer_code_redeemed`.
    /// Absent rather than blank when StoreKit carried none.
    case offerId               = "offer_id"
    case tankOrdinal           = "tank_ordinal"
    case creatureStage         = "creature_stage"
    case creatureStageIndex    = "creature_stage_index"
    /// Standing state on `tank_viewed`: how many of the steps bar's segments
    /// are lit, `0...tank.growthSegmentsPerBar` - one segment per growth-stage
    /// transition, so 4 for a 5-stage fish and 6 for the 7-stage moray. A
    /// bucketed index, never a step count or a fraction - it describes app
    /// state, where a count would be a HealthKit-derived measurement of the
    /// user.
    ///
    /// It has to be the bar the user is looking at, because it is read against
    /// `creature_stage_index`: the creature's stage never goes backwards, so a
    /// step count that comes down - or a stage floor carried over from when
    /// something other than steps grew the creature - leaves the creature ahead
    /// of its bar. On different denominators that comparison says nothing.
    ///
    /// The wire id stays `steps_segment`: renaming it would split a shipped
    /// history in two for a cosmetic gain. The denominator did move, though,
    /// with the release that made the steps bar the growth bar - before that it
    /// reported the journey's 5-segment scenery index - so rows either side of
    /// that release are not on one scale and must not be summed.
    ///
    /// Absent unless a tank is active: a completed tank's bar is full by
    /// definition, so a terminal value there would say nothing.
    case stepsSegment          = "steps_segment"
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
    /// How many walk reminders exist.
    ///
    /// **A mutating event reports the schedule it LANDS ON; a non-mutating one reports the
    /// schedule it found.** So `walk_reminders_added` / `_toggled` / `_deleted` state where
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
    /// the same lands-on rule - so on `walk_reminders_toggled` it agrees with `enabled`
    /// rather than disagreeing with it by one.
    case enabledCount          = "enabled_count"
    /// The hour of day a reminder was set to, 0-23. What people actually pick, which is
    /// the only evidence there is for what the defaults should be.
    case hour                  = "hour"
    /// Which week the Progress tab's Your steps landed on, counted back from this one: `0` this
    /// week, `1` last week, up to `3`. On `progress_steps_week_changed`.
    case weeksAgo              = "weeks_ago"
    /// Which of the Progress tab's cards an event is about, by its stable id (`goals_met`,
    /// `your_plan`, `plan_progress`, `your_companion`, `your_steps`, `changes`, `activity_level`,
    /// `activity_calendar`, `personal_bests`, `tank_records`). On `progress_card_viewed`.
    ///
    /// Not `card`, which named the Stats cards on the retired `stats_unlock_tapped`: property
    /// names are global, and one reused for another vocabulary mixes the two in one breakdown.
    case progressCard          = "progress_card"
    case daysToComplete        = "days_to_complete"
    case family                = "family"
    case widgetCount           = "widget_count"
    case widgetFamilies        = "widget_families"
    case feedbackMessageLength = "feedback_message_length"
    case outcome               = "outcome"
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
    /// Which kind of notification a `push_opened` came from — a walk reminder,
    /// or on older rows a water reminder or the retired milestone push.
    case pushKind              = "push_kind"
    /// Which colour morph an event is about. Absent rather than empty when the
    /// creature is canonical - a blank string would show up as its own variant
    /// in a breakdown.
    case variantId             = "variant_id"
    // Two properties retired with the morph purchase (2.4.0), never to be
    // reused: `has_credit`, which said whether an unspent $0.99 credit was in
    // hand when the sheet opened, and `has_bought_morph`, which carried the
    // buyer cohort on the paywall funnel so a small purchase could be tested
    // as a lead-in to a subscription. Neither describes anything now that the
    // morph is free to everyone who can open the app - and `has_bought_morph`
    // never had a true value to carry, because no morph was ever bought.
    /// Where a morph event happened - the naming step, the tank's morph button,
    /// or a variety's encyclopedia entry. Its own axis rather than a generic
    /// `source`: PostHog keeps the history behind that older, retired name, so
    /// reusing it would mix two unrelated vocabularies in one global property.
    ///
    /// The whole reason the tank button exists is the guess that it converts
    /// better than a screen opened once per tank; without this the two are
    /// indistinguishable and that guess stays unmeasured.
    ///
    /// **It rides the three funnel HEADS too, where it is constant.**
    /// `morph_viewed`, `morph_button_tapped` and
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
    /// It used to ride the `paywall_*` funnel too, when a morph sheet's upsell
    /// line opened the paywall. That line went with every other paywall entry
    /// point inside the app, so the value now appears only on morph events.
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
    /// The special offer, over the paywall after a cancel at Apple's payment sheet. Its
    /// close reports `paywall` again, the screen it reveals.
    case paywallSpecialOffer = "paywall_special_offer"
    /// The gift a cancel at Apple's payment sheet puts up, in front of the special offer.
    case paywallGift         = "paywall_gift"
    case themePicker         = "theme_picker"
    case themePickerJourney  = "theme_picker_journey"
    case themePickerSpecies  = "theme_picker_species"
    case themePickerNaming   = "theme_picker_naming"
    case morph               = "morph"
    case settings
    case feedback
    case walkReminders       = "walk_reminders"
    case gallery             = "gallery"
    case galleryEntry        = "gallery_entry"
    case gallerySpeciesRoster = "gallery_species_roster"
    case speciesDetail       = "species_detail"
    case morphDetail         = "morph_detail"
    case tank                = "tank"
    case progress            = "progress"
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

    /// Whether this event may leave the app while it is backgrounded: the id's
    /// allowlist, plus `paywall_gate_decision` when - and only when - the gate
    /// asked for a paywall. The value is spelled out because `Tank` owns the
    /// outcome enum and this target cannot see it; `GateDecision.Outcome`'s raw
    /// value must stay `paywall_requested`.
    public var isDeliverableInBackground: Bool {
        if id == .paywallGateDecision {
            return properties[.gateDecision] == .string("paywall_requested")
        }
        return id.isDeliverableInBackground
    }
}

public enum AnalyticsCommand: Hashable, Sendable {
    case track(AnalyticsEvent)
    case screen(AnalyticsScreen)
    case identify(userId: String, traits: [String: AnalyticsValue] = [:])
    case reset
}
