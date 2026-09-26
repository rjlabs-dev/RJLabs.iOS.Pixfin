# Onboarding additions: reviews on the prices page

**Temporary working spec**, holding the one addition still to build: real App Store reviews on the paywall's prices page (P3). It began as five additions to the onboarding tour and the paywall, taken from a second reference onboarding; pages 1 to 4 (the `rating` page, the meet page's bar, the `commit` page and the companion's disc on the question pages) are built and described in README §3.10. README §3.16 points here; where this file or the code disagrees with it, this file and the code win. The file is deleted once page 5 is built (the last section says how).

**How to use it.** Start a conversation with *"Build page 5 from ONBOARDING_ADDITIONS_SPEC.md"*. While page 5's **Status** is *Blocked*, check its condition first and build nothing until it holds. Once it is built, set its Status to *Built*, add an *As built* note (where things live, and the decisions its section left open), and do its *README to fix*.

**The reference app** is Brainrot, a screen-time app with a brain mascot, whose onboarding was captured on 2026-09-25 as one screen recording, `~/Desktop/ScreenRecording_09-25-2026 2.MP4`, while that file exists. Page 5 names the moment it borrows from as a timestamp in that recording. README §3.10's *reference app* is a different one, the calorie tracker the question tour follows; the code's comments call this one *the second reference app*.

**Building it** follows the rules the first four pages did:

- **Real proof only.** No star average, ratings count, user count, subscriber count or logo anywhere on the paywall, and nothing added to a review (README §3.10's *Only honest numbers and honest proof*).
- **Strings in all nine languages**, written straight into the catalogs, with a separate review pass (README Stack §3.3). The reviews themselves are never translated.
- **Tests:** reducer tests for every branch, the snapshot test code (baselines are recorded by hand, so no `__Snapshots__` file is created, moved or deleted), and the UI tests extended where the paywall changes.
- **Where things live:** analytics ids in `Sources/Analytics/AnalyticsModels.swift`, accessibility ids in `Sources/SharedUI/AccessibilityID.swift`, strings in `Sources/Paywall/Resources/Localizable.xcstrings`, and the funnel's properties in `PaywallFeature.funnelProperties`.

## 5. Real App Store reviews on the prices page (P3)

- **Status:** Blocked until Pixfin has at least three written App Store reviews worth quoting: real, from the last six months, four or five stars, and about the app rather than its price. The tour's `rating` page is what should produce them. Last checked on 2026-09-26: Apple's public feeds held no written review in any of 169 storefronts, and the listing's one rating (5 stars, in LT) has no text.
- **Reference:** 2:40, *"Choose your Brainrot Plan"*: three 5-star testimonial cards directly under the two plan cards, each a first name and the review, then *"Join 2890 recent happy subscribers"*, which is not copied: it is invented proof.
- **Job:** the honest version of that wall, where the reader weighs the price.
- **Where:** P3 (`PaywallScreenContent`, in both presentations), after the Restore and Redeem block and before the benefit rows. Restore and Redeem stay directly under the prices (README §3.16).
- **Screen:** up to three cards on the plan rows' glass, each with that review's own stars (drawn from its rating, never an average), the quote, and the reviewer's App Store nickname with the month it was written. No avatars, since App Store reviews have none and Brainrot's are stock photos, and no heading that makes a claim.
- **Data:** bundled, verbatim, and refreshed by hand each release, in `Sources/Paywall/Resources/PaywallReviews.json` (`id`, `quote`, `nickname`, `stars`, `storefront`, `language`, `date`), decoded into a `PaywallReview` model. No network and no remote config (README Stack §14).
- **Rules:**
  - Quoted verbatim, and shortened only at a sentence boundary, with an ellipsis.
  - Never translated. A reader sees reviews in their own language first, then English originals, at most three in all.
  - A review comes out when its author changes it or asks.
  - Nothing is added: no *verified*, no count, no average.
- **Sourcing:** App Store Connect's Ratings and Reviews, or Apple's public feed, one storefront at a time: `https://itunes.apple.com/<cc>/rss/customerreviews/page=1/id=6778206531/sortby=mostrecent/json`. Sweep every storefront, since a quotable review can come from any market.
- **Analytics:** `paywall_reviews_viewed { review_count }` the first time the section is half in view in a presentation (`onScrollVisibilityChange`, as `paywall_benefit_viewed` does), carrying the funnel's properties (`PaywallFeature.funnelProperties`). It is not on the background allowlist (`AnalyticsEventId.isDeliverableInBackground`): it records something a person saw on screen.
- **Accessibility ids:** `paywall.reviews`, and `paywall.review.<id>` on each card.
- **VoiceOver:** each card is one element: *"5 stars. {quote}. {nickname}, {month}"*.
- **Tests:** decoding the bundle; choosing by language (the reader's first, then English, at most three); no section when there are no reviews; snapshots with fixture reviews; the event once per presentation.
- **README to fix:** §3.16's P3 description. §3.10's *Only honest numbers and honest proof* already names a real review, quoted verbatim, as the one proof allowed.

## When the work is done

Checking pages 1 to 4's *README to fix* and tidying README §3.10 were done on 2026-09-26, when §3.10's pointer to this file went. What is left, once page 5 is built:

1. Check that page 5's *README to fix* was done.
2. Tidy README §3.16 for the reviews.
3. Remove README §3.16's pointer to this file, and delete this file.
