import AppDependencies
import ComposableArchitecture
import CreatureCarousel
import Models
import Onboarding
import Progression
import SharedUI
import SwiftUI
import UIKit

// MARK: - The week

/// The reader's last week of steps, as the walk page draws it: each day's steps, and what they add
/// up to - the plan they set, and how soon that plan grows a companion (`StepPace`).
///
/// **Only a week with something honest to say.** A read with too few recorded days makes none, and
/// the walk page starts the plan from the tour's answers instead, as the tour's plan page does.
///
/// **Never reported.** Every number here is a HealthKit-derived measurement of the reader.
public struct PaywallWeek: Hashable, Sendable {

    /// The days read, oldest first: the seven before today.
    public let counts: [Int]
    /// The plan the days set, and what it means for the next companion.
    public let pace: StepPace

    public init(counts: [Int], pace: StepPace) {
        self.counts = counts
        self.pace = pace
    }

    /// The week `dailyCounts` makes, projected onto a tank of `stepsBudget` steps, or `nil` when
    /// there is nothing honest to say.
    public init?(dailyCounts: [DayCount], stepsBudget: Int) {
        guard let pace = StepPace(dailyCounts: dailyCounts, stepsBudget: stepsBudget) else { return nil }
        self.init(counts: dailyCounts.suffix(StepPace.windowDays).map(\.count), pace: pace)
    }
}

// MARK: - The stories

/// Multi-select answers do not carry a rank. Specific current barriers get the first
/// slot. The second compares corroborating signals for forgetting and for a reward.
///
/// **The last three are the evidence cards, and the reader's goals order them.** Each answers
/// goals from the tour's goal page (`goal(answering:from:)`): the mind card more energy and a
/// better mood, the longevity card a healthy daily habit, the outdoors card losing weight, getting
/// fitter and time outside. A card that answers a ticked goal moves ahead of one that does not, in
/// the goal page's order, and names that goal at its top. Without goals they keep their old order.
struct WalkStories {
    enum Story: Hashable {
        case weather, busy, start, scrolling, effort, flexible
        case reminder, growth(Set<RewardReason>), mind, longevity, outdoors
    }

    enum RewardReason: CaseIterable, Hashable {
        case boredom, motivation, meaning, lowPressure

        var label: String {
            switch self {
            case .boredom: String(localized: "Boredom", bundle: .module)
            case .motivation: String(localized: "Motivation", bundle: .module)
            case .meaning: String(localized: "More meaning", bundle: .module)
            case .lowPressure: String(localized: "No streak pressure", bundle: .module)
            }
        }
    }

    let cards: [Story]
    let goals: Set<OnboardingProfile.Goal>

    /// The evidence cards, in the order they stand without goals.
    static let evidence: [Story] = [.mind, .longevity, .outdoors]

    /// The first goal the reader ticked, in the goal page's order, that `story` answers, or nil.
    static func goal(answering story: Story, from goals: Set<OnboardingProfile.Goal>) -> OnboardingProfile.Goal? {
        let answers: Set<OnboardingProfile.Goal> = switch story {
        case .mind: [.energy, .mood]
        case .longevity: [.habit]
        case .outdoors: [.weight, .fitness, .outside]
        default: []
        }
        return OnboardingProfile.Goal.allCases.first { answers.contains($0) && goals.contains($0) }
    }

    func goal(answering story: Story) -> OnboardingProfile.Goal? {
        Self.goal(answering: story, from: goals)
    }

    init(
        obstacles: Set<OnboardingProfile.Obstacle>,
        prior: Set<OnboardingProfile.OtherAppsReason>,
        goals: Set<OnboardingProfile.Goal> = []
    ) {
        self.goals = goals
        let forget = (obstacles.contains(.forget) ? 2 : 0) + (prior.contains(.forgot) ? 1 : 0)
        let boredom = (obstacles.contains(.boring) ? 2 : 0) + (prior.contains(.boring) ? 1 : 0)
        let motivation = obstacles.contains(.motivation) ? 2 : 0
        let streak = prior.contains(.streak) ? 1 : 0
        let meaning = prior.contains(.meaning) ? 1 : 0
        let rewardStrength = max(boredom, motivation, streak, meaning)
        var rewardReasons: Set<RewardReason> = []
        if boredom > 0 { rewardReasons.insert(.boredom) }
        if motivation > 0 { rewardReasons.insert(.motivation) }
        if meaning > 0 { rewardReasons.insert(.meaning) }
        if streak > 0 { rewardReasons.insert(.lowPressure) }

        let first: Story = if obstacles.contains(.weather) { .weather }
        else if obstacles.contains(.busy) { .busy }
        else if obstacles.contains(.start) { .start }
        else if forget > 0 { .reminder }
        else if obstacles.contains(.scrolling) { .scrolling }
        else if prior.contains(.effort) { .effort }
        else { .flexible }

        let second: Story = first != .reminder && forget > rewardStrength ? .reminder : .growth(rewardReasons)
        let order = OnboardingProfile.Goal.allCases
        let rank: (Story) -> Int = { story in
            Self.goal(answering: story, from: goals).flatMap { order.firstIndex(of: $0) } ?? order.count
        }
        // A stable sort: cards answering no goal keep their old order behind the rest.
        let evidence = Self.evidence.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
        cards = [first, second] + evidence
    }
}

// MARK: - The page

/// The walk page: the guided flow's first page, and its second on the new-tank gate, after the
/// carousel. The one walk page every guided paywall draws: the plan rising from the reader's week
/// to 8,000 steps a day, then cards built from their answers, then the showcase and the prices.
///
/// **It works for a reader the tour never asked.** A lapsed subscriber, or anyone else with no
/// companion chosen, gets "Your walking plan" with the stand-in creature in the art, and the
/// cards their missing answers lead to. It claims to be "Based on your answers" only where there
/// are some (`isBasedOnAnswers`).
///
/// **It names no price.** The price is on the prices page.
struct PaywallWalkPage: View {
    let store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    let statusBarBottom: CGFloat
    let homeIndicatorOverlap: CGFloat

    @SharedReader(.onboardingProfile) private var profile: OnboardingProfile
    @SharedReader(.weatherEnabled) private var weatherEnabled: Bool
    @Dependency(\.date.now) private var now
    @Dependency(\.locationService) private var locationService
    @Dependency(\.weatherService) private var weatherService
    @Dependency(\.notificationsService) private var notificationsService
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17
    @Environment(\.paywallPageScale) private var pageScale
    @State private var page: Int? = 0
    @State private var forecast: TankForecast?
    @State private var reminderScheduled = false

    private var walkStories: WalkStories {
        WalkStories(
            obstacles: profile.obstacles ?? [],
            prior: profile.triedOtherApps == .yes ? profile.otherAppsReasons ?? [] : [],
            goals: profile.goals ?? []
        )
    }

    private var stories: [WalkStories.Story] { walkStories.cards }

    private var companionName: String? {
        store.chosenName ?? store.chosenSpecies?.defaultCompanionName
    }

    private var dailyGoal: Int { store.stepPace?.dailyGoal ?? store.starterGoal }

    /// The height under the status bar the page wants at its phone size, which an iPad's height
    /// is measured against to draw it larger (`PaywallPageScale`).
    static let scaleReferenceRoom: CGFloat = 780

    /// How much larger than its phone size the page is drawn: the paywall's rule
    /// (`PaywallPageScale`), against the room this page wants (`scaleReferenceRoom`).
    static func pageScale(width: CGFloat, room: CGFloat, textGrowth: CGFloat) -> CGFloat {
        PaywallPageScale.scale(
            width: width,
            room: room,
            referenceRoom: scaleReferenceRoom,
            textGrowth: textGrowth
        )
    }

    /// Whether the plan really came from the tour's questions. A reader who never answered them
    /// gets the same page, and the line saying it was based on their answers would be untrue.
    static func isBasedOnAnswers(_ profile: OnboardingProfile) -> Bool {
        profile.activity != nil || profile.goals != nil || profile.obstacles != nil
    }

    var body: some View {
        // On an iPad the whole page is drawn larger, its type and the button included, as far
        // as both the width and the height allow (`PaywallPageScale`). At its phone size it left
        // a phone-wide column in the middle of the screen with most of the height empty.
        GeometryReader { screen in
            let scale = Self.pageScale(
                width: screen.size.width,
                room: screen.size.height - max(0, statusBarBottom),
                textGrowth: bodySize / 17
            )
            page(scale: scale)
                .environment(\.paywallPageScale, scale)
        }
        .task(id: scenePhase) {
            reminderScheduled = false
            guard scenePhase == .active, stories.contains(.reminder),
                  let time = profile.walkTime,
                  OnboardingFeature.hasScheduledTourReminder(at: time) else { return }
            let authorized = await notificationsService.isAuthorized()
            if !Task.isCancelled { reminderScheduled = authorized }
        }
        .task(id: scenePhase) {
            forecast = nil
            guard scenePhase == .active else { return }
            // A forecast goes stale after half an hour and at midnight, and the card then stops
            // showing its window, so the page fetches again rather than falling back for good.
            while !Task.isCancelled {
                let result = await loadForecast()
                if Task.isCancelled { return }
                forecast = result
                guard stories.first == .weather else { return }
                try? await Task.sleep(for: .seconds(Self.forecastRefreshDelay(after: result, now: .now)))
            }
        }
    }

    private func page(scale: CGFloat) -> some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                let width = min(540 * scale, viewport.size.width)
                let topInset = max(0, statusBarBottom)
                let room = max(0, viewport.size.height - topInset)
                // The phone's arithmetic, in the phone's points: the room measured at the page's
                // scale, and every size it gives multiplied back up.
                let phoneRoom = room / scale
                let phoneChartHeight = min(82, max(28, 28 + (phoneRoom - 440) / 4))
                let roomForCard = phoneRoom - 276 - (phoneChartHeight - 26) - 20 - max(0, bodySize - 17) * 8
                let extraRoom = textSize.isAccessibilitySize ? 0 : max(0, roomForCard - 332)
                let phoneSectionSpacing = 10 + min(8, extraRoom / 12)
                let phoneCardHeight: CGFloat = textSize.isAccessibilitySize ? 290 :
                    min(432, max(168, roomForCard - 2 * (phoneSectionSpacing - 10)))
                let chartHeight = phoneChartHeight * scale
                let sectionSpacing = phoneSectionSpacing * scale
                let cardHeight = phoneCardHeight * scale
                let bottomPadding: CGFloat = (extraRoom > 0 ? 12 : 4) * scale

                ScrollView {
                    VStack(spacing: sectionSpacing) {
                        heading
                            .padding(.horizontal, 18 * scale)
                        PaywallPlanGraph(
                            startGoal: dailyGoal,
                            measuredAverage: store.stepPace?.dailyAverage,
                            hasReadWeek: store.hasReadWeek,
                            today: now,
                            chartHeight: chartHeight
                        )
                        .padding(.horizontal, 18 * scale)

                        VStack(spacing: 4 * scale) {
                            carousel(width: width, minimumHeight: cardHeight, scale: scale)
                            pagination(scale: scale)
                        }
                    }
                    .frame(width: width)
                    // Share the spare height above and below the content on tall screens.
                    .frame(minHeight: extraRoom > 0 ? max(0, room - 6 * scale - bottomPadding) : 0)
                    .padding(.top, topInset + 6 * scale)
                    .padding(.bottom, bottomPadding)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityIdentifier(AccessibilityID.Paywall.walk)
            }

            Button {
                store.send(.nextTapped)
            } label: {
                ChosenCreatureLabel(
                    species: store.chosenSpecies,
                    title: Text("Let's get started!", bundle: .module),
                    reduceMotion: reduceMotion,
                    scale: scale
                )
                .paywallButtonLabel()
            }
            .buttonStyle(PaywallPrimaryButtonStyle())
            .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
            .accessibilityIdentifier(AccessibilityID.Paywall.walkContinue)
            .frame(maxWidth: 504 * scale)
            .padding(.horizontal, 18 * scale)
            .padding(.top, 6 * scale)
            .padding(.bottom, max(12 * scale, homeIndicatorOverlap + 4))
        }
    }

    private var heading: some View {
        VStack(spacing: 3 * pageScale) {
            if Self.isBasedOnAnswers(profile) {
                Text("Based on your answers", bundle: .module)
                    .paywallFont(.subheadline, weight: .semibold)
                    .sceneOverlayForegroundStyle(secondary: true)
            }

            Group {
                if let companionName {
                    Text("Your plan with \(companionName)", bundle: .module)
                } else {
                    Text("Your walking plan", bundle: .module)
                }
            }
            .paywallFont(.title2, weight: .bold)
            .sceneOverlayForegroundStyle()
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused(focusedStep, equals: .walk)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func carousel(width: CGFloat, minimumHeight: CGFloat, scale: CGFloat) -> some View {
        let peek: CGFloat = 20 * scale
        let walkStories = walkStories
        let cards = walkStories.cards
        return ScrollView(.horizontal) {
            HStack(spacing: 8 * scale) {
                ForEach(cards.indices, id: \.self) { index in
                    WalkStoryCard(
                        story: cards[index],
                        goal: walkStories.goal(answering: cards[index]),
                        species: store.drawnCompanion,
                        name: companionName,
                        time: profile.walkTime,
                        placements: store.tourPlacements ?? profile.placements ?? [],
                        forecast: weatherEnabled ? forecast : nil,
                        reminderScheduled: reminderScheduled,
                        dailyGoal: dailyGoal,
                        minimumHeight: minimumHeight,
                        selected: (page ?? 0) == index,
                        reduceMotion: reduceMotion,
                        isFirst: index == 0
                    )
                    .frame(width: max(0, width - 36 * scale - peek))
                    .accessibilityHidden((page ?? 0) != index)
                    .id(index)
                }
            }
            .scrollTargetLayout()
            // Measure the tallest card, then give every card the row's height.
            .fixedSize(horizontal: false, vertical: true)
        }
        .contentMargins(.leading, 18 * scale, for: .scrollContent)
        .contentMargins(.trailing, 18 * scale + peek, for: .scrollContent)
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollPosition(id: $page, anchor: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func pagination(scale: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(stories.indices, id: \.self) { index in
                let selected = (page ?? 0) == index
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                        page = index
                    }
                } label: {
                    Capsule()
                        .fill(Color.primary.opacity(selected ? 0.85 : 0.27))
                        .frame(width: (selected ? 14 : 6) * scale, height: 6 * scale)
                        .frame(width: 44 * scale, height: 44 * scale)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Card \(index + 1) of \(stories.count)", bundle: .module))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    /// The dry window as times, never dates: "22:00 – 23:00" within a day, and with the weekday
    /// on both ends when it runs into tomorrow ("Sat 22:00 – Sun 06:00"), since the forecast
    /// looks a day ahead. A window ending at midnight stays a same-day range ("22:00 – 00:00").
    static func windowText(_ window: DateInterval, calendar: Calendar, locale: Locale) -> String {
        if calendar.isDate(window.start, inSameDayAs: window.end) {
            let formatter = DateIntervalFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateTemplate = "jm"
            return formatter.string(from: window.start, to: window.end)
        }

        // Interval formatting can add calendar dates when the endpoints fall on different days.
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        let endsAtMidnight = calendar.dateInterval(of: .day, for: window.start)?.end == window.end
        formatter.setLocalizedDateFormatFromTemplate(endsAtMidnight ? "jm" : "EEEjm")
        return "\(formatter.string(from: window.start)) – \(formatter.string(from: window.end))"
    }

    /// How long the page waits before fetching again: until the forecast it has goes stale (half
    /// an hour after it was fetched, or midnight if that comes first), or five minutes after a
    /// fetch that brought nothing back.
    static func forecastRefreshDelay(
        after forecast: TankForecast?, now: Date, calendar: Calendar = .current
    ) -> TimeInterval {
        guard let forecast else { return 5 * 60 }
        var stale = forecast.fetchedAt.addingTimeInterval(TankForecast.cacheLifetime)
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: forecast.fetchedAt)) {
            stale = min(stale, midnight)
        }
        return max(1, stale.timeIntervalSince(now))
    }

    private func loadForecast() async -> TankForecast? {
        guard stories.first == .weather, weatherEnabled, await locationService.authorizationStatus() == .allowed else {
            return nil
        }
        do {
            let location = try await locationService.approximateLocation()
            let forecast = try await weatherService.forecast(at: location)
            guard await locationService.authorizationStatus() == .allowed else { return nil }
            return forecast
        } catch {
            return nil
        }
    }
}

private struct PaywallPlanGraph: View {
    let startGoal: Int
    let measuredAverage: Int?
    let hasReadWeek: Bool
    let today: Date
    let chartHeight: CGFloat

    @Environment(\.calendar) private var calendar
    @Environment(\.paywallPageScale) private var scale

    private var points: [WalkPlanProjection.Point] { WalkPlanProjection.curve(startingAt: startGoal) }
    private var holdsTarget: Bool { startGoal >= WalkPlanProjection.targetSteps }
    private var maintains: Bool { (measuredAverage ?? startGoal) >= WalkPlanProjection.targetSteps }
    private var accent: Color { Color(red: 0.10, green: 0.48, blue: 0.76) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4 * scale) {
            HStack(alignment: .firstTextBaseline) {
                Text(maintains ? "Maintain your routine" : "Estimated progress", bundle: .module)
                    .paywallFont(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Planned steps/day", bundle: .module)
                    .paywallFont(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            if hasReadWeek, let end = points.last {
                HStack(alignment: .center, spacing: 10 * scale) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Starting target", bundle: .module)
                            .paywallFont(.caption)
                            .foregroundStyle(.secondary)
                        Text(startGoal, format: .number)
                            .paywallFont(.subheadline, weight: .bold)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                    targetCallout(end.steps)
                }

                chart(end: end)
                    .frame(height: chartHeight)
                    .accessibilityHidden(true)

                HStack(alignment: .firstTextBaseline, spacing: 10 * scale) {
                    Text("Now", bundle: .module)
                    Spacer(minLength: 0)
                    if let date = calendar.date(byAdding: .day, value: end.day, to: today) {
                        Text(date, format: .dateTime.month(.abbreviated).day().year())
                            .multilineTextAlignment(.trailing)
                    }
                }
                .paywallFont(.caption, weight: .semibold)

                if let measuredAverage {
                    Text("Recorded average: \(measuredAverage, format: .number) steps/day", bundle: .module)
                        .paywallFont(.caption)
                        .foregroundStyle(.secondary)
                }
                if maintains {
                    Text("Keep taking the walks that already fit your day.", bundle: .module)
                        .paywallFont(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: chartHeight + 42 * scale)
                    .accessibilityLabel(Text("Loading your walking plan", bundle: .module))
            }
        }
        .padding(.horizontal, 13 * scale)
        .padding(.vertical, 9 * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20 * scale))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Paywall.walkComparison)
    }

    private func targetCallout(_ steps: Int) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            VStack(spacing: 0) {
                Text(maintains ? "Maintain" : "Target", bundle: .module)
                    .paywallFont(.caption2, weight: .semibold)
                Text(steps, format: .number)
                    .paywallFont(.subheadline, weight: .bold)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10 * scale)
            .padding(.vertical, 4 * scale)
            .background(.background, in: RoundedRectangle(cornerRadius: 9 * scale))
            .overlay {
                RoundedRectangle(cornerRadius: 9 * scale)
                    .strokeBorder(accent, lineWidth: 1.2 * scale)
            }
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: 8 * scale, y: 0))
                path.addLine(to: CGPoint(x: 4 * scale, y: 5 * scale))
                path.closeSubpath()
            }
            .fill(accent)
            .frame(width: 8 * scale, height: 5 * scale)
            .padding(.trailing, 8 * scale)
            .accessibilityHidden(true)
        }
    }

    private func chart(end: WalkPlanProjection.Point) -> some View {
        Canvas { context, size in
            guard end.day > 0, size.width > 20 else { return }
            let left: CGFloat = 5 * scale
            let right = size.width - 12 * scale
            let top: CGFloat = 5 * scale
            let bottom = size.height - 5 * scale
            let span = max(1, end.steps - startGoal)
            let plotted = points.map { point in
                CGPoint(
                    x: left + (right - left) * CGFloat(point.day) / CGFloat(end.day),
                    y: holdsTarget ? top : bottom - (bottom - top) * CGFloat(point.steps - startGoal) / CGFloat(span)
                )
            }
            guard let first = plotted.first, let last = plotted.last else { return }

            for y in [top, (top + bottom) / 2] {
                let guide = Path { path in
                    path.move(to: CGPoint(x: left, y: y))
                    path.addLine(to: CGPoint(x: right, y: y))
                }
                context.stroke(guide, with: .color(.secondary.opacity(0.28)), style: StrokeStyle(lineWidth: scale, dash: [3 * scale, 4 * scale]))
            }
            let baseline = Path { path in
                path.move(to: CGPoint(x: left, y: bottom))
                path.addLine(to: CGPoint(x: right, y: bottom))
            }
            context.stroke(baseline, with: .color(.secondary.opacity(0.35)), lineWidth: scale)

            var line = Path()
            line.addLines(plotted)
            var area = line
            area.addLine(to: CGPoint(x: right, y: bottom))
            area.addLine(to: CGPoint(x: left, y: bottom))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(
                Gradient(colors: [accent.opacity(0.2), accent.opacity(0.04)]),
                startPoint: CGPoint(x: left, y: top),
                endPoint: CGPoint(x: left, y: bottom)
            ))
            context.stroke(line, with: .color(accent), style: StrokeStyle(lineWidth: 2 * scale, lineCap: .round))
            for point in [first, last] {
                let marker = Path(ellipseIn: CGRect(x: point.x - 4 * scale, y: point.y - 4 * scale, width: 8 * scale, height: 8 * scale))
                context.fill(marker, with: .style(.background))
                context.stroke(marker, with: .color(accent), lineWidth: 1.7 * scale)
            }
        }
    }
}

private struct WalkStoryCard: View {
    let story: WalkStories.Story
    /// The goal from the tour this card answers, named at its top, or nil.
    let goal: OnboardingProfile.Goal?
    let species: Species?
    let name: String?
    let time: OnboardingProfile.WalkTime?
    let placements: Set<OnboardingProfile.Placement>
    let forecast: TankForecast?
    let reminderScheduled: Bool
    let dailyGoal: Int
    let minimumHeight: CGFloat
    let selected: Bool
    let reduceMotion: Bool
    let isFirst: Bool

    @Environment(\.paywallPageScale) private var scale
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @State private var showsStudyInfo = false
    @State private var showsStudy = false
    @AccessibilityFocusState private var studyFocus: StudyFocus?

    private enum StudyFocus: Hashable {
        case infoButton, panelTitle
    }

    private var showsPhotoWithoutPanel: Bool {
        switch story {
        case .busy, .flexible, .scrolling, .start, .longevity: true
        default: false
        }
    }

    private var artHeight: CGFloat { min(106 * scale, max(52 * scale, minimumHeight * 0.32)) }

    private var clockTime: Date? {
        guard let hour = time?.hour, (0..<24).contains(hour),
              let minute = time?.minute, (0..<60).contains(minute) else { return nil }
        return Calendar.current.date(from: DateComponents(hour: hour, minute: minute))
    }

    var body: some View {
        Group {
            if story == .mind {
                mindCard
            } else if story == .weather {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    let window = forecast.flatMap { forecast in
                        forecast.isStale(at: timeline.date) ? nil : forecast.bestWalkingWindow(at: timeline.date)
                    }
                    storyContent(walkingWindow: window)
                }
            } else {
                storyContent()
            }
        }
        .frame(maxWidth: .infinity, minHeight: minimumHeight, maxHeight: .infinity)
        .background { cardBackground }
        .foregroundStyle(story == .mind ? Color(red: 0.08, green: 0.11, blue: 0.14) : .white)
        .accessibilityHidden(showsStudyInfo)
        .allowsHitTesting(!showsStudyInfo)
        .overlay {
            if showsStudyInfo {
                studyInfoPanel
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22 * scale))
        .accessibilityElement(children: .contain)
        .onChange(of: selected) { _, isSelected in
            if !isSelected { showsStudyInfo = false }
        }
        .sheet(isPresented: $showsStudy) {
            studyWebView
        }
    }

    private func storyContent(walkingWindow: DateInterval? = nil) -> some View {
        VStack(alignment: .leading, spacing: 7 * scale) {
            if story == .longevity {
                Group {
                    if let goal {
                        goalLine(goal)
                    } else {
                        Text("Walking and longevity", bundle: .module)
                    }
                }
                .paywallFont(.caption, weight: .semibold)
                .foregroundStyle(Color(red: 0.91, green: 0.91, blue: 0.79))
            } else if isFirst, let reason = obstacleReason {
                Text(reason, bundle: .module)
                    .paywallFont(.caption, weight: .semibold)
                    .foregroundStyle(Color(red: 0.78, green: 0.88, blue: 0.92))
            } else if case let .growth(reasons) = story {
                growthReasonLine(reasons)
                    .paywallFont(.caption, weight: .semibold)
                    .foregroundStyle(Color(red: 0.68, green: 0.86, blue: 0.91))
            }
            if story != .outdoors {
                Text(storyTitle, bundle: .module)
                    .paywallFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            if story == .outdoors {
                if let goal {
                    goalLine(goal)
                        .paywallFont(.caption, weight: .semibold)
                }
                Text("Your workout. No gym required.", bundle: .module)
                    .paywallFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
            } else if story == .reminder {
                reminder
            } else if !showsPhotoWithoutPanel {
                illustration(walkingWindow: walkingWindow)
                    .opacity(reduceMotion || selected ? 1 : 0.82)
                    .scaleEffect(reduceMotion || selected ? 1 : 0.98)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: selected)
                Spacer(minLength: 0)
            }
            caption
                .paywallFont(.footnote)
        }
        // Pin the column to the card's leading edge. On cards with no
        // full-width illustration it would otherwise shrink to its longest
        // line and sit centred.
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15 * scale)
    }

    /// "Your goal: More energy": the goal from the tour this card answers, at its top, so the
    /// page says which of the reader's answers each card is for.
    private func goalLine(_ goal: OnboardingProfile.Goal) -> Text {
        Text("Your goal: \(goal.label)", bundle: .module)
    }

    private var obstacleReason: LocalizedStringKey? {
        switch story {
        case .weather: "Weather"
        case .busy: "Busy days"
        case .start: "Where to start"
        case .scrolling: "Less scrolling"
        case .effort: "Less effort"
        case .reminder: "Forgetting"
        case .flexible, .growth, .mind, .longevity, .outdoors: nil
        }
    }

    /// The weather card always sells the dry-window readout, the one thing Pixfin does about
    /// the weather, whether or not a forecast could be read here.
    private var storyTitle: LocalizedStringKey {
        switch story {
        case .weather:
            return "Find your window."
        case .busy:
            return "A little space in your day."
        case .start:
            return "Your pace. Your starting point."
        case .scrolling:
            return "Less screen. More world."
        case .effort, .flexible:
            return "A walk that fits your life."
        case .reminder:
            guard isFirst else { return "A nudge to walk." }
            if reminderScheduled, let clockTime {
                return "A nudge at \(clockTime, format: .dateTime.hour().minute())."
            }
            return "A reason to remember."
        case .growth:
            return "Make your steps mean something."
        case .mind:
            return "A walk for your mind."
        case .longevity:
            return "A walk for your future."
        case .outdoors:
            return "Your workout. No gym required."
        }
    }

    @ViewBuilder
    private func illustration(walkingWindow: DateInterval?) -> some View {
        switch story {
        case .weather:
            if let forecast, let walkingWindow {
                weatherWindow(walkingWindow, attribution: forecast.attribution)
            } else {
                badge("Know when it’s dry", icon: "cloud.sun.fill")
            }
        case .effort:
            badge("Automatic step counting", icon: "shoeprints.fill")
        case .growth:
            growth
        case .busy, .flexible, .reminder, .scrolling, .start, .mind, .longevity, .outdoors:
            EmptyView()
        }
    }

    @ViewBuilder
    private var caption: some View {
        switch story {
        case .weather:
            Text("Your tank’s sky can show when it’s dry enough to head out.", bundle: .module)
        case .busy, .flexible:
            if let time = preferredWalkingTime {
                Text("Your usual walking time · \(time.bold())", bundle: .module)
            } else {
                Text("Pair a short walk with something you already do.", bundle: .module)
            }
        case .start:
            Text("Pick a familiar route and start at a pace that feels easy.", bundle: .module)
        case .scrolling:
            Text("Put your phone away and take a short walk.", bundle: .module)
        case .effort:
            Text("Carry your phone or wear your watch and let your steps add up.", bundle: .module)
        case .reminder:
            VStack(alignment: .leading, spacing: 4 * scale) {
                if let clockTime {
                    if reminderScheduled && !isFirst {
                        Text("Reminder set for \(clockTime, format: .dateTime.hour().minute())", bundle: .module)
                    } else if !reminderScheduled {
                        Text("Preferred time: \(clockTime, format: .dateTime.hour().minute())", bundle: .module)
                    }
                }
                Label {
                    Text("Companion placement: \(Text(placement, bundle: .module))", bundle: .module)
                } icon: {
                    Image(systemName: placementIcon)
                }
                if !reminderScheduled {
                    Text("You can turn on walking reminders in Pixfin.", bundle: .module)
                }
            }
        case let .growth(reasons):
            if reasons.contains(.lowPressure) || reasons.contains(.motivation) {
                Text("New stages to discover. Miss a day and nothing resets.", bundle: .module)
            } else {
                Text("Real growth. New places. A collection you keep.", bundle: .module)
            }
        case .mind:
            EmptyView()
        case .longevity:
            VStack(alignment: .leading, spacing: 0) {
                Text("7,000 daily steps were linked to a 47% lower risk of death than 2,000 steps in adult studies.", bundle: .module)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4 * scale) {
                    Text("Ding et al., 2025", bundle: .module)
                        .paywallFont(.caption2)
                    Spacer(minLength: 0)
                    studyInfoButton
                }
            }
        case .outdoors:
            Text("Take your usual route or find a new one.", bundle: .module)
        }
    }

    private var preferredWalkingTime: Text? {
        if time?.option != .varies, let clockTime {
            return Text(clockTime, format: .dateTime.hour().minute())
        }
        switch time?.option {
        case .morning: return Text("Morning", bundle: .module)
        case .lunch: return Text("Lunch break", bundle: .module)
        case .afterWork: return Text("After work", bundle: .module)
        case .evening: return Text("Evening", bundle: .module)
        case .varies, nil: return nil
        }
    }

    private var placement: LocalizedStringKey {
        if placements.contains(.watch) { return "Apple Watch" }
        if placements.contains(.homeScreen) { return "Home Screen" }
        if placements.contains(.lockScreen) { return "Lock Screen" }
        return "In Pixfin"
    }

    private var placementIcon: String {
        if placements.contains(.watch) { return "applewatch" }
        if placements.contains(.homeScreen) { return "square.grid.2x2" }
        if placements.contains(.lockScreen) { return "lock.rectangle" }
        return "iphone"
    }

    private var reminder: some View {
        OnboardingReminderPreview(species: species, name: name, goal: dailyGoal)
            .sceneOverlayBackdrop(brightInLightMode: false)
            .frame(maxWidth: .infinity)
    }

    private var growth: some View {
        let grownHeight = min(156 * scale, minimumHeight * 0.45)
        let grownIsRevealed = reduceMotion || selected

        // Each caption lives in its picture's column, centred under it, so it
        // stays under its own creature whatever the language or text size. The
        // young column is wider than its sprite so a long caption can wrap
        // under it; both sprites sit in a box of the grown one's height, so
        // the two captions start on the same line.
        let youngSide = grownHeight * 0.52
        let youngColumnWidth = grownHeight * 0.78
        let laterStages = species.map { Array($0.growthStages.dropFirst().dropLast()) } ?? []
        let youngStage = laterStages.first { $0.id == "ephyra" || $0.id == "juvenile" }
            ?? laterStages.first

        return HStack(alignment: .top, spacing: 8 * scale) {
            VStack(spacing: 4 * scale) {
                Group {
                    if let species {
                        sprite(species, stage: youngStage)
                            .frame(width: youngSide, height: youngSide)
                    }
                }
                .frame(height: species == nil ? 0 : grownHeight)
                .accessibilityHidden(true)
                Text("Small beginnings", bundle: .module)
            }
            .frame(width: youngColumnWidth)

            if species != nil {
                Image(systemName: "arrow.right")
                    .paywallFont(.footnote, weight: .semibold)
                    .foregroundStyle(Color(red: 0.61, green: 0.80, blue: 0.85))
                    .frame(height: grownHeight)
                    .accessibilityHidden(true)
            }

            VStack(spacing: 4 * scale) {
                if let species {
                    sprite(species, stage: species.growthStages.last)
                        .frame(height: grownHeight)
                        .frame(maxWidth: .infinity)
                        .shadow(color: Color(red: 0.61, green: 0.90, blue: 0.93).opacity(0.24), radius: 10 * scale)
                        .scaleEffect(grownIsRevealed ? 1 : 0.78)
                        .offset(x: grownIsRevealed ? 0 : -8 * scale)
                        .opacity(grownIsRevealed ? 1 : 0.4)
                        .animation(
                            reduceMotion || !selected ? nil : .timingCurve(0.1, 0.5, 0.2, 1, duration: 1.4),
                            value: selected
                        )
                        .accessibilityHidden(true)
                }
                Text("Grows with your walks", bundle: .module)
            }
            .frame(maxWidth: .infinity)
        }
        .paywallFont(.caption, weight: .medium)
        .multilineTextAlignment(.center)
        .padding(.vertical, 4 * scale)
    }

    private func growthReasonLine(_ reasons: Set<WalkStories.RewardReason>) -> Text {
        let labels = WalkStories.RewardReason.allCases.filter { reasons.contains($0) }.map(\.label)
        if !labels.isEmpty {
            return Text(verbatim: labels.joined(separator: " • "))
        }
        if let name {
            return Text("Your companion: \(name)", bundle: .module)
        }
        return Text("Your companion", bundle: .module)
    }

    @ViewBuilder
    private func sprite(_ species: Species, stage: GrowthStage?) -> some View {
        if let stage, let image = species.image(.stage(stage)) {
            image.resizable().scaledToFit()
        } else {
            Image(systemName: species.symbolPlaceholder)
                .resizable().scaledToFit()
        }
    }

    private var mindCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 7 * scale) {
                Group {
                    if let goal {
                        goalLine(goal)
                    } else {
                        Text("Walking and attention", bundle: .module)
                    }
                }
                .paywallFont(.caption, weight: .semibold)
                .foregroundStyle(mindSecondary)
                Text("A walk for your mind.", bundle: .module)
                    .paywallFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 16 * scale)
            .padding(.top, 14 * scale)

            Spacer(minLength: 10 * scale)

            HStack(alignment: .bottom, spacing: 8 * scale) {
                Text("After sitting quietly", bundle: .module)
                    .frame(maxWidth: .infinity)
                Text("After a 20-min walk", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .paywallFont(.caption, weight: .semibold)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8 * scale)
            .padding(.bottom, 4 * scale)

            GeometryReader { proxy in
                Image(decorative: "walk-story-attention", bundle: .module)
                    .resizable()
                    .scaledToFit()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .background(Color(white: 0.44))
            }
            .frame(height: min(178 * scale, minimumHeight * 0.49))
            .opacity(reduceMotion || selected ? 1 : 0.9)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: selected)

            HStack(spacing: 4 * scale) {
                Text("Can a short walk help you focus?", bundle: .module)
                    .paywallFont(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)

                studyInfoButton
            }
            .foregroundStyle(mindSecondary)
            .padding(.leading, 16 * scale)
            .padding(.trailing, 6 * scale)
            .padding(.vertical, 4 * scale)
        }
    }

    private var studyInfoButton: some View {
        Button {
            showsStudyInfo = true
        } label: {
            Image(systemName: "info.circle")
                .paywallFont(.body)
                .frame(minWidth: 44 * scale, minHeight: 44 * scale)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("About this study", bundle: .module))
        .accessibilityFocused($studyFocus, equals: .infoButton)
    }

    private var studyInfoPanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                Text(story == .longevity ? "What the research found" : "What the study found", bundle: .module)
                    .paywallFont(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($studyFocus, equals: .panelTitle)
                    .padding(.top, 10)

                Spacer(minLength: 0)

                Button(role: .close, action: closeStudyInfo) {
                    Image(systemName: "xmark")
                        .paywallFont(.subheadline, weight: .semibold)
                        .frame(width: 44, height: 44)
                        .background(.quaternary, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close", bundle: .module))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if story == .longevity {
                        Text("A 2025 review combined 14 studies for its analysis of deaths in adults. Compared with 2,000 steps a day, 7,000 was associated with a 47% lower risk of death from any cause during follow-up.", bundle: .module)
                        Text("This is a relative comparison between groups. The studies observed people's habits, and other differences in health and lifestyle may partly explain the link. Your personal benefit will vary.", bundle: .module)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("In a small study, 20 children did a focus task after sitting quietly and after a 20-minute treadmill walk. After walking, they answered more accurately on the harder parts of the task.", bundle: .module)
                        Text("The colors are an illustration. Researchers used sensors on the scalp to record electrical signals during the task.", bundle: .module)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        showsStudy = true
                    } label: {
                        Text(story == .longevity ? "Read Ding et al., 2025" : "Read Hillman et al., 2009", bundle: .module)
                            .underline()
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityAddTraits(.isLink)
                }
                .paywallFont(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(14)
        .foregroundStyle(Color.primary)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
        .padding(10)
        .background(.black.opacity(0.17))
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, closeStudyInfo)
        .onAppear { studyFocus = .panelTitle }
    }

    private func closeStudyInfo() {
        showsStudyInfo = false
        studyFocus = .infoButton
    }

    private var studyWebView: some View {
        NavigationStack {
            HostedWebPageView(
                url: URL(string: story == .longevity
                    ? "https://pubmed.ncbi.nlm.nih.gov/40713949/"
                    : "https://pmc.ncbi.nlm.nih.gov/articles/PMC2667807/")!,
                title: Text(story == .longevity ? "Walking and longevity" : "Walking and attention", bundle: .module),
                accessibilityIdentifier: story == .longevity ? "paywall.walk.longevity-study" : "paywall.walk.attention-study"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { showsStudy = false }
                }
            }
        }
    }

    private var mindSecondary: Color {
        Color(red: 0.23, green: 0.30, blue: 0.35)
    }

    private func badge(_ label: LocalizedStringKey, icon: String) -> some View {
        Label {
            Text(label, bundle: .module)
        } icon: {
            Image(systemName: icon)
        }
        .paywallFont(.headline)
        .frame(maxWidth: .infinity, minHeight: artHeight * 0.7)
        .padding(7 * scale)
        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14 * scale))
    }


    private func weatherWindow(_ window: DateInterval, attribution: TankForecast.Attribution) -> some View {
        VStack(alignment: .leading, spacing: 3 * scale) {
            Label {
                Text("Low rain chance", bundle: .module)
            } icon: {
                Image(systemName: "cloud.sun")
            }
            .paywallFont(.caption, weight: .semibold)
            Text(PaywallWalkPage.windowText(window, calendar: calendar, locale: locale))
                .paywallFont(.subheadline, weight: .bold)
            Link(destination: attribution.legalURL) {
                if let data = attribution.darkMark, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .renderingMode(.original)
                        .resizable().scaledToFit()
                        .frame(width: 70 * scale, height: 14 * scale)
                } else {
                    Text("Apple Weather", bundle: .module)
                        .paywallFont(.caption2)
                }
            }
            .tint(.white)
            .accessibilityLabel(Text("Apple Weather attribution", bundle: .module))
            .padding(.vertical, 3 * scale)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8 * scale)
        .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 14 * scale))
    }

    @ViewBuilder
    private var cardBackground: some View {
        switch story {
        case .weather:
            photo("walk-story-rain", topShade: 0.64)
        case .outdoors:
            photo("walk-story-outdoors", topShade: 0)
        case .growth:
            growthBackground
        case .busy, .flexible:
            photo("walk-story-schedule", topShade: 0.78)
        case .scrolling:
            photo("walk-story-scrolling", topShade: 0.8)
        case .start:
            photo("walk-story-starting", topShade: 0.74)
        case .longevity:
            photo("walk-story-longevity", topShade: 0.5)
                .scaleEffect(reduceMotion || selected ? 1 : 1.025)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: selected)
        case .mind:
            Color(red: 0.90, green: 0.90, blue: 0.88)
        case .reminder:
            photo("walk-story-reminder", topShade: 0.66)
        default:
            gradient(Color(red: 0.12, green: 0.36, blue: 0.36), Color(red: 0.05, green: 0.21, blue: 0.27))
        }
    }

    private var growthBackground: some View {
        EllipticalGradient(
            stops: [
                .init(color: Color(red: 0.086, green: 0.396, blue: 0.482), location: 0),
                .init(color: Color(red: 0.027, green: 0.20, blue: 0.278), location: 0.43),
                .init(color: Color(red: 0.008, green: 0.071, blue: 0.118), location: 1)
            ],
            center: UnitPoint(x: 0.65, y: 0.30),
            endRadiusFraction: 0.85
        )
        .overlay {
            Canvas { context, size in
                var shafts = Path()
                for position in stride(from: 0.12, through: 1.15, by: 0.19) {
                    let x = size.width * position
                    shafts.move(to: CGPoint(x: x, y: 0))
                    shafts.addLine(to: CGPoint(x: x - size.height * 0.38, y: size.height))
                }
                context.stroke(
                    shafts,
                    with: .color(Color(red: 0.76, green: 1, blue: 1).opacity(0.065)),
                    lineWidth: 9
                )
            }
            .blur(radius: 6)
            .mask {
                LinearGradient(
                    stops: [.init(color: .black, location: 0), .init(color: .clear, location: 0.78)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func gradient(_ top: Color, _ bottom: Color) -> LinearGradient {
        LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func photo(_ asset: String, topShade: Double) -> some View {
        GeometryReader { proxy in
            Image(decorative: asset, bundle: .module)
                .resizable().scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .overlay {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(topShade), location: 0),
                        .init(color: .clear, location: 0.36),
                        .init(color: .black.opacity(0.88), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
        }
    }
}
