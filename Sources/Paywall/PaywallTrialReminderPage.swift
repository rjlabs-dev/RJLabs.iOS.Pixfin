import ComposableArchitecture
import CreatureCarousel
import Models
import SharedUI
import SwiftUI

/// The trial reminder: "We'll remind you before your trial ends" over the free week as a
/// timeline - today the tank starts, in 5 days a reminder, in 7 days the end - then the check
/// row saying nothing is due now, and "Continue for free", which moves on to the prices. There
/// is no price on it.
///
/// **Its job is to make "cancel anytime" believable with a promise the app keeps.** The
/// reminder is real: a purchase that starts the free week queues it (`TrialReminder`), for the
/// reader's walk time two days before the charge. A line saying so is only honest because a
/// scheduled local notification needs nothing running when it comes due - unlike the
/// tank-completion push, which was removed for promising what it could not deliver.
///
/// **On the flow only while the free week is on offer** (`State.showsTrial`), right after the
/// trial offer, so everyone who reads it can start the week it describes. It says the
/// companion's name where the tour gave one, and "your first tank" or "your next tank" where it
/// did not, the trial offer's rule.
///
/// **"As long as notifications are on" shows only when they are not.** The reminder is queued
/// either way and iOS shows it if they are on by then; the line is the one caveat a reader with
/// notifications off needs, and noise for everybody else - which is most readers, since the
/// tour asks for them on page 16.
///
/// **Laid out as the headline over the timeline, one block centred in the page** above the
/// pinned bar the trial offer pins too (`PaywallTrialBar`). The timeline is the page's picture:
/// the reference app draws a bell here, and this page draws what the bell stands for.
struct PaywallTrialReminderPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding

    enum Metrics {
        /// Between the headline and the timeline, and the least room above the block and below
        /// it: the trial offer's.
        static let spacing: CGFloat = 24
        /// The timeline's widest, on an iPad: a card of three short rows stretched across a
        /// 13-inch page would be mostly empty glass.
        static let maxTimelineWidth: CGFloat = 460
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                // A scroll view for the largest text sizes, where the block outgrows the page;
                // everywhere else the block is shorter than the page and sits in its middle.
                ScrollView {
                    content
                        .frame(maxWidth: .infinity, minHeight: viewport.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }

            PaywallTrialBar(
                ctaKey: "Paywall.TrialReminder.CTA",
                accessibilityID: AccessibilityID.Paywall.trialReminderContinue
            ) {
                store.send(.nextTapped)
            }
        }
        // A container of its own, so the page's root id stays on it: an identifier on a plain
        // stack would be handed down to every element inside and replace the button's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.trialReminder)
    }

    private var content: some View {
        VStack(spacing: Metrics.spacing) {
            header

            PaywallTrialTimeline(rows: rows)
                .frame(maxWidth: Metrics.maxTimelineWidth)
        }
        .padding(.horizontal, CreatureCarouselTankLayout.Metrics.horizontalMargin)
        .padding(.vertical, Metrics.spacing)
    }

    // MARK: The headline

    /// The promise, and under it the one condition on it, when that condition does not hold.
    private var header: some View {
        VStack(spacing: 12) {
            Text("Paywall.TrialReminder.Title", bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: .trialReminder)

            if store.showsNotificationsOffCaption {
                Text("Paywall.TrialReminder.NotificationsOff", bundle: .module)
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, CreatureCarouselTankLayout.Metrics.lineMargin
                        - CreatureCarouselTankLayout.Metrics.horizontalMargin)
                    .accessibilityIdentifier(AccessibilityID.Paywall.trialReminderNotificationsOff)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: The timeline

    /// Today, the reminder, the end - the free week in the order it happens.
    private var rows: [PaywallTrialTimeline.Row] {
        [
            .init(
                id: "today",
                symbol: "lock.open.fill",
                label: Text("Paywall.TrialReminder.Today", bundle: .module),
                line: todayLine
            ),
            .init(
                id: "reminder",
                symbol: "bell.fill",
                label: Text("Paywall.TrialReminder.Reminder", bundle: .module),
                line: Text("Paywall.TrialReminder.Reminder.Line", bundle: .module)
            ),
            .init(
                id: "end",
                symbol: "crown.fill",
                label: Text("Paywall.TrialReminder.End", bundle: .module),
                line: Text("Paywall.TrialReminder.End.Line", bundle: .module)
            ),
        ]
    }

    /// "Pip's tank starts. Everything is unlocked." The name is the reader's own text, so it goes
    /// in as an argument, never as part of a key. Without one, the reader's first tank or their
    /// next (`State.startsFirstTank`), as the trial offer says it.
    private var todayLine: Text {
        if let name = store.chosenName {
            return Text("Paywall.TrialReminder.Today.Line \(name)", bundle: .module)
        }
        return store.startsFirstTank
            ? Text("Paywall.TrialReminder.Today.Line.FirstTank", bundle: .module)
            : Text("Paywall.TrialReminder.Today.Line.NextTank", bundle: .module)
    }
}

// MARK: - The timeline card

/// The free week as stops on a line: a disc per stop, joined by a rail, each beside its moment
/// and one sentence, on the prices page's glass.
///
/// **A symbol on every stop, never colour alone**, and the symbols are what each stop is -
/// the lock that opens, the reminder's bell, the crown the week turns into - so the card reads
/// in a glance and to somebody who cannot tell the accent from the ink.
struct PaywallTrialTimeline: View {

    struct Row: Identifiable {
        let id: String
        let symbol: String
        let label: Text
        let line: Text
    }

    let rows: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                PaywallTrialTimelineRow(row: row, isLast: index == rows.count - 1)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        // Each stop is one element to VoiceOver, its moment and its sentence read together,
        // in the order they happen.
        .accessibilityElement(children: .contain)
    }
}

/// One stop: its disc and the rail down to the next, beside its moment and its sentence.
private struct PaywallTrialTimelineRow: View {

    let row: PaywallTrialTimeline.Row
    let isLast: Bool

    /// The disc grows with the text beside it, and so does the inset that sets the moment's
    /// first line level with the disc's middle.
    @ScaledMetric(relativeTo: .headline) private var disc: CGFloat = 34
    @ScaledMetric(relativeTo: .headline) private var labelInset: CGFloat = 6

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 4) {
                Image(systemName: row.symbol)
                    .font(.system(size: disc * 0.45, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: disc, height: disc)
                    .background(Circle().fill(Color.accentColor))

                // The rail runs the rest of the row, gap included, down to the next disc. The
                // row is sized to its words (`fixedSize` below), so the rail takes whatever
                // height the sentence gives it, at any text size.
                if !isLast {
                    Capsule()
                        .fill(Color.accentColor.opacity(0.35))
                        .frame(width: 3)
                        .frame(maxHeight: .infinity)
                        .padding(.bottom, 4)
                }
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                row.label
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                row.line
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, labelInset)
            .padding(.bottom, isLast ? 0 : 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
