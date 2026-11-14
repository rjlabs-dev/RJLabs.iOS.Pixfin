import ComposableArchitecture
import CreatureCarousel
import Models
import SharedUI
import SwiftUI

/// **The reminder page** (`GuidedStep.reminder`, 2026-11-15): "When should we remind you before
/// your trial ends?", between the showcase and the prices, while the free trial can be started.
/// Duolingo's page before its prices, made Pixfin's.
///
/// - **The companion with a bell** under the question: the creature the showcase drew, its adult
///   sprite, the bell giving a little ring every few seconds (still under Reduce Motion).
/// - **Two rows, the days themselves**: the date a reminder two days before the trial's end
///   falls on, then three, each with "2 days before" beside it. **"2 days before" is
///   preselected**, as the prices page preselects Yearly, so the button always moves on: a page
///   one tap from the prices should not stop a reader to make them pick.
/// - **"🐠 Cancel anytime"** over the button, the prices page's own line.
/// - **"Try 14 days for free"** moves on to the prices and buys nothing. On the way it asks for
///   notifications where the reader has never been asked, and moves on whatever they answer;
///   where they declined before it says, kindly, that the reminder needs notifications on, with
///   a way to Settings and a way on (`PaywallFeature.notificationsOffAlertState`).
///
/// The days are drawn from when the page came on screen (`State.reminderTrialEnd`): the trial a
/// purchase made now would start ends then, and the reminder the purchase queues falls on the
/// day picked (`TrialReminder`).
struct PaywallReminderPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// Where the status bar ends, measured down from the page's top: the page is laid out from
    /// the screen's top edge, so the title has to clear it and the navigation bar under it.
    let statusBarBottom: CGFloat
    /// How far the home indicator's strip runs over the page's bottom, which the button stands
    /// clear of, as on the showcase.
    let homeIndicatorOverlap: CGFloat

    /// The navigation bar's height under the status bar, where the back arrow sits: the title
    /// starts below it.
    static let navigationBarHeight: CGFloat = 44

    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17

    var body: some View {
        GeometryReader { proxy in
            let pageScale = PaywallPageScale.scale(
                width: proxy.size.width,
                room: proxy.size.height - max(0, statusBarBottom) - Self.navigationBarHeight,
                referenceRoom: Self.referenceHeight,
                textGrowth: bodySize / 17
            )
            ScrollView {
                content
                    .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .environment(\.paywallPageScale, pageScale)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.reminder)
    }

    /// The room the page wants under the status bar at a phone's size, which an iPad scales it
    /// against.
    static let referenceHeight: CGFloat = 760

    private var content: some View {
        PaywallReminderContent(
            store: store,
            focusedStep: focusedStep,
            reduceMotion: reduceMotion,
            topInset: max(0, statusBarBottom) + Self.navigationBarHeight,
            homeIndicatorOverlap: homeIndicatorOverlap
        )
    }
}

/// The page's column. `internal` so the snapshot suite can draw it at a device's size.
struct PaywallReminderContent: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// How far down the page the status bar and the navigation bar under it reach: the title
    /// starts under both, clear of the back arrow.
    let topInset: CGFloat
    let homeIndicatorOverlap: CGFloat

    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        VStack(spacing: 0) {
            Text("Paywall.Reminder.Title", bundle: .module)
                .paywallFont(.title, weight: .heavy)
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: .reminder)
                .padding(.top, topInset + 12 * pageScale)

            Spacer(minLength: 24 * pageScale)

            PaywallReminderBell(species: store.drawnCompanion, reduceMotion: reduceMotion)
                .frame(width: 260 * pageScale, height: 170 * pageScale)
                .accessibilityHidden(true)

            Spacer(minLength: 24 * pageScale)

            VStack(spacing: 12 * pageScale) {
                ForEach(TrialReminder.Lead.pageOrder, id: \.self) { lead in
                    PaywallReminderOption(
                        lead: lead,
                        day: day(for: lead),
                        isSelected: store.reminderLead == lead
                    ) {
                        store.send(.reminderLeadSelected(lead))
                    }
                }
            }

            Spacer(minLength: 24 * pageScale)

            bottomBar
        }
        .padding(.horizontal, 20 * pageScale)
        .frame(maxWidth: 520 * pageScale)
        .frame(maxWidth: .infinity)
        .padding(.bottom, max(12 * pageScale, homeIndicatorOverlap + 4))
        // The alert for a reader who declined notifications before; the reducer clears it when
        // a button closes it.
        .alert($store.scope(\.notificationsOffAlert, action: \.notificationsOffAlert))
    }

    /// The day the reminder would fall on, from the trial a purchase made now would start.
    private func day(for lead: TrialReminder.Lead) -> Date? {
        store.reminderTrialEnd.flatMap { TrialReminder.day(trialEnd: $0, lead: lead, calendar: .current) }
    }

    /// "🐠 Cancel anytime" over the button.
    private var bottomBar: some View {
        VStack(spacing: 14 * pageScale) {
            HStack(spacing: 6 * pageScale) {
                Text(verbatim: "🐠")
                    .accessibilityHidden(true)
                Text("Paywall.Plans.CancelAnytime", bundle: .module)
            }
            .accessibilityElement(children: .combine)
            .paywallFont(.body, weight: .medium)
            .sceneOverlayForegroundStyle()
            .multilineTextAlignment(.center)

            Button {
                store.send(.reminderContinueTapped)
            } label: {
                ChosenCreatureLabel(
                    species: store.chosenSpecies,
                    title: Text("Paywall.Reminder.Continue \(PaywallFeature.freeTrialDays)", bundle: .module),
                    reduceMotion: reduceMotion,
                    scale: pageScale
                )
                .paywallButtonLabel()
            }
            .buttonStyle(PaywallPrimaryButtonStyle())
            .disabled(store.isCheckingNotifications)
            .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
            .accessibilityIdentifier(AccessibilityID.Paywall.reminderContinue)
        }
    }
}

/// One day to be reminded on, as a solid card the plan cards' shape: the date on the leading
/// side, bold, and "2 days before" on the trailing one. The picked card in the accent over a
/// pale accent wash, the other in grey over the page's background, with the plan cards' deeper
/// bottom edge.
private struct PaywallReminderOption: View {

    let lead: TrialReminder.Lead
    /// The date it falls on, or `nil` before the page has its days, which draws the row
    /// without one.
    let day: Date?
    let isSelected: Bool
    let onTap: () -> Void

    @Environment(\.paywallPageScale) private var pageScale

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12 * pageScale) {
                Group {
                    if let day {
                        Text(day, format: .dateTime.month(.wide).day())
                    } else {
                        Text(verbatim: " ")
                    }
                }
                .paywallFont(.title3, weight: .bold)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)

                Text("Paywall.Reminder.DaysBefore \(lead.rawValue)", bundle: .module)
                    .paywallFont(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 20 * pageScale)
            .padding(.vertical, 18 * pageScale)
            .frame(maxWidth: .infinity)
            .background {
                shape.fill(Color(uiColor: .systemBackground))
                if isSelected {
                    shape.fill(Color.accentColor.opacity(0.08))
                }
            }
            .overlay {
                shape.strokeBorder(edge, lineWidth: 2.5 * pageScale)
            }
            .background {
                shape.fill(edge).offset(y: PaywallPlanCard.lipDepth * pageScale)
            }
            .padding(.bottom, PaywallPlanCard.lipDepth * pageScale)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.Paywall.reminderOption(daysBefore: lead.rawValue))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PaywallPlanCard.cornerRadius * pageScale, style: .continuous)
    }

    private var edge: Color {
        isSelected ? .accentColor : Color(uiColor: .systemGray4)
    }
}

/// The companion with a bell beside it: the creature's adult sprite, and a gold bell at its
/// leading side that gives a short ring every few seconds, still under Reduce Motion.
/// Decorative: the question above says what the page is about.
private struct PaywallReminderBell: View {

    let species: Species?
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.height
            ZStack {
                if let species {
                    CreatureHeroArt(
                        species: species,
                        stage: species.growthStages.last,
                        metrics: .init(bandHeight: side, inset: side * 0.08, placeholderSize: side * 0.5)
                    )
                    .frame(width: proxy.size.width, height: side)
                }

                bell(size: side * 0.42)
                    .offset(x: -proxy.size.width * 0.36, y: -side * 0.22)
            }
            .frame(width: proxy.size.width, height: side)
        }
    }

    @ViewBuilder
    private func bell(size: CGFloat) -> some View {
        let drawing = Image(systemName: "bell.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(
                LinearGradient(
                    colors: [Color(red: 1, green: 0.84, blue: 0.2), Color(red: 0.95, green: 0.62, blue: 0.05)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: .black.opacity(0.2), radius: size * 0.06, y: size * 0.04)
            .frame(width: size, height: size)
        if reduceMotion {
            drawing
        } else {
            KeyframeAnimator(initialValue: 0.0, repeating: true) { angle in
                drawing.rotationEffect(.degrees(angle), anchor: .top)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(0, duration: 2.2)
                    CubicKeyframe(-16, duration: 0.1)
                    CubicKeyframe(14, duration: 0.14)
                    CubicKeyframe(-10, duration: 0.14)
                    CubicKeyframe(7, duration: 0.14)
                    CubicKeyframe(0, duration: 0.16)
                }
            }
        }
    }
}
