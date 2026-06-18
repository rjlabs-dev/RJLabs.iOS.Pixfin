import Analytics
import AppDependencies
import Charts
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI
import UIKit

/// Weekly stats — rolling-7-day daily steps + daily water-log counts shown
/// as two stacked bar charts inside a single card, each with its own 7-day
/// average. Presented as a sheet
/// from the Home tab's "Days active" pill. Single entry point; the share
/// button renders a weekly-summary card through `SharingService`.
///
/// Steps half: gated on HealthKit authorization. `isAuthorized() == false`
/// or a thrown read falls back to a "Connect Apple Health" prompt that
/// deep-links to Settings. Water half: always renders from
/// `HydrationRepository.dailyCounts(from:to:)` regardless of HealthKit state.
@Reducer
public struct StatsFeature {

    public init() {}

    // MARK: State

    @ObservableState
    public struct State: Equatable {

        var dailySteps: [DayCount]
        var dailyWater: [DayCount]
        var isLoadingSteps: Bool
        var isLoadingWater: Bool
        var stepsAccess: StepsAccess
        var windowStart: Date
        var windowEnd: Date
        var errorAlert: ErrorAlert.State
        var reduceMotion: Bool

        public init() {
            // Seed with Date() — the reducer recomputes from
            // @Dependency(\.date.now) when .onLoad fires, so callers
            // never see this initial value on screen. Tests construct
            // State() and immediately send .onLoad under a controlled
            // clock.
            let calendar = Calendar.current
            let todayStart = calendar.startOfDay(for: Date())
            self.windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
            self.windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            self.dailySteps     = []
            self.dailyWater     = []
            self.isLoadingSteps = false
            self.isLoadingWater = false
            self.stepsAccess    = .unknown
            self.errorAlert     = ErrorAlert.State()
            self.reduceMotion   = false
        }
    }

    /// HealthKit access state for the steps half. `granted` covers both
    /// "got samples" and "got an empty array after auth" — an empty chart
    /// is not the Connect prompt. `denied` covers both "isAuthorized()
    /// returned false" and "dailySteps threw" — a failed read looks like
    /// no access to the user, and the Connect prompt is the friendlier
    /// surface than an error alert.
    public enum StepsAccess: Equatable, Sendable {
        case unknown
        case granted
        case denied
    }

    // MARK: Action

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case errorAlert(ErrorAlert.Action)

        case onLoad
        case stepsAuthChecked(Bool)
        case loadStepsCompleted(Result<[DayCount], Error>)
        case loadWaterCompleted(Result<[DayCount], Error>)

        case closeTapped
        case shareTapped
        case connectAppleHealthTapped
        case reduceMotionChanged(Bool)

        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case dismissed
    }

    // MARK: Dependencies

    @Dependency(\.healthKitService)    var healthKitService
    @Dependency(\.hydrationRepository) var hydrationRepository
    @Dependency(\.sharingService)      var sharingService
    @Dependency(\.date.now)            var now

    // MARK: Body

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                let calendar = Calendar.current
                let todayStart = calendar.startOfDay(for: now)
                let windowEnd   = calendar.date(byAdding: .day, value: 1,  to: todayStart) ?? todayStart
                let windowStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
                state.windowStart   = windowStart
                state.windowEnd     = windowEnd
                state.isLoadingSteps = true
                state.isLoadingWater = true
                return .merge(
                    .run { [healthKitService] send in
                        let authorized = await healthKitService.isAuthorized()
                        await send(.stepsAuthChecked(authorized))
                    },
                    .run { [hydrationRepository, windowStart, windowEnd] send in
                        await send(.loadWaterCompleted(Result {
                            try await hydrationRepository.dailyCounts(
                                from: windowStart,
                                to: windowEnd
                            )
                        }))
                    }
                )

            case let .stepsAuthChecked(authorized):
                guard authorized else {
                    state.stepsAccess = .denied
                    state.isLoadingSteps = false
                    return .none
                }
                state.stepsAccess = .granted
                return .run { [healthKitService, from = state.windowStart, to = state.windowEnd] send in
                    await send(.loadStepsCompleted(Result {
                        try await healthKitService.dailySteps(from: from, to: to)
                    }))
                }

            case .loadStepsCompleted(.success(let counts)):
                state.isLoadingSteps = false
                state.dailySteps = counts
                return .none

            case .loadStepsCompleted(.failure):
                // Silent fallback. A failed read looks like no access from
                // the user's POV — the Connect prompt is the friendlier
                // surface than an error alert. Water-side failures get the
                // alert because there's no authorization layer to blame.
                state.isLoadingSteps = false
                state.stepsAccess = .denied
                return .none

            case .loadWaterCompleted(.success(let counts)):
                state.isLoadingWater = false
                state.dailyWater = counts
                return .none

            case .loadWaterCompleted(.failure):
                state.isLoadingWater = false
                return .send(.errorAlert(.show(
                    title: StatsFeature.errorTitle,
                    message: StatsFeature.waterLoadFailedMessage
                )))

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .shareTapped:
                // Render the weekly-stats summary card and present the share
                // sheet. Fire-and-forget — no follow-up action; analytics is
                // tracked in the `.analytics` modifier.
                return .run { [steps = state.dailySteps, water = state.dailyWater, start = state.windowStart, end = state.windowEnd, sharingService] _ in
                    await sharingService.share(.statsSummary(StatsShareData(
                        steps: steps,
                        water: water,
                        windowStart: start,
                        windowEnd: end
                    )))
                }

            case .connectAppleHealthTapped:
                // Action exists so the future analytics event has a
                // place to land; URL-open is handled at the view layer
                // via @Environment(\.openURL).
                return .none

            case let .reduceMotionChanged(value):
                state.reduceMotion = value
                return .none

            case .errorAlert:
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { _, action in
            switch action {
            case .onLoad:
                return [.screen(.stats)]
            case .shareTapped:
                return [.track(.init(id: .statsShareTapped))]
            default:
                return []
            }
        }
    }
}

// MARK: - Localized constants exposed for tests

extension StatsFeature {

    public static let errorTitle = String(
        localized: "Stats.Error.Title",
        bundle: .module
    )
    public static let waterLoadFailedMessage = String(
        localized: "Stats.Error.WaterLoadFailed",
        bundle: .module
    )
}

// MARK: - View

public struct StatsView: View {

    @Bindable var store: StoreOf<StatsFeature>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<StatsFeature>) {
        self.store = store
    }

    public var body: some View {
        StatsContent(store: store)
            .onLoad { store.send(.onLoad) }
            .onChange(of: reduceMotion, initial: true) { _, new in
                store.send(.reduceMotionChanged(new))
            }
    }
}

/// Inner content view — no `.onLoad` and no env-driven reduce-motion
/// observer, so snapshot tests can render it against any pre-set State
/// without auto-load or env writes racing the Inert dependency stubs.
/// `internal` so `@testable import Stats` exposes it.
struct StatsContent: View {

    @Bindable var store: StoreOf<StatsFeature>
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle("Stats.Weekly.Title")
                    weeklyCard
                }
                .padding(16)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Stats.root)
            .navigationTitle(Text("Stats.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.Stats.close)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.send(.shareTapped)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Text("Stats.Share", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Stats.share)
                }
            }
            .alert($store.scope(state: \.errorAlert.alert, action: \.errorAlert.alert))
        }
    }

    /// Section header above a stats card — bold, left-aligned, and an
    /// accessibility header so VoiceOver can jump between sections. Reused
    /// as more titled cards (monthly, calendar, …) stack below it.
    private func sectionTitle(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.title2.weight(.bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    /// The single weekly-stats card: the date-range header plus the steps
    /// and water charts stacked inside one material panel, split by a
    /// hairline divider. (Previously two separate cards with the header
    /// floating above them.)
    private var weeklyCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            dateRangeHeader
            stepsHalf
            Divider()
            waterHalf
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.regularMaterial)
        }
    }

    private var dateRangeHeader: some View {
        Text(
            "Stats.DateRange \(store.windowStart.formatted(.dateTime.month(.abbreviated).day())) \(displayEnd.formatted(.dateTime.month(.abbreviated).day()))",
            bundle: .module
        )
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Display end-of-window is the last day inclusive — `windowEnd` is
    /// exclusive (`startOfDay(tomorrow)`), so the user-facing range reads
    /// "May 13 – May 19" while the query window is `[May 13, May 20)`.
    private var displayEnd: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: store.windowEnd) ?? store.windowEnd
    }

    @ViewBuilder
    private var stepsHalf: some View {
        switch store.stepsAccess {
        case .denied:
            ConnectAppleHealthPrompt {
                store.send(.connectAppleHealthTapped)
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
        case .unknown, .granted:
            ChartSection(
                titleKey: "Stats.Steps.Title",
                data: store.dailySteps,
                isLoading: store.isLoadingSteps,
                reduceMotion: store.reduceMotion
            )
        }
    }

    private var waterHalf: some View {
        ChartSection(
            titleKey: "Stats.Water.Title",
            data: store.dailyWater,
            isLoading: store.isLoadingWater,
            reduceMotion: store.reduceMotion
        )
    }
}

// MARK: - Subviews

/// A single metric's chart section — title, the literal "Total ÷ N = Avg"
/// summary line, and the bar chart. No card chrome of its own; the parent
/// `weeklyCard` supplies the one material panel that wraps both sections.
struct ChartSection: View {

    let titleKey: LocalizedStringKey
    let data: [DayCount]
    let isLoading: Bool
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titleKey, bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            // Explicit division line ("Total 25,000 ÷ 7 = Avg 3,571")
            // makes the calculation literal — no ambiguity about where
            // the average comes from. ÷ and = render the same in every
            // locale; the localized parts are just the "Total" / "Avg"
            // labels. Hidden when there's no data so we never render a
            // degenerate "0 ÷ 0 = 0" formula.
            if !data.isEmpty {
                summaryLine
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
            }
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 160, maxHeight: 160)
            } else {
                chart
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Single `Text` built via `LocalizedStringKey` string interpolation
    /// — the iOS 26 replacement for the deprecated `Text + Text`
    /// concatenation. The three pre-formatted numbers come in as `%@`
    /// placeholders in the catalog key; translators get the whole
    /// template as one unit and can reorder words for different syntax.
    /// Pre-formatting via `Int.formatted()` keeps locale-aware grouping
    /// separators ("3,571" / "3 571" depending on locale) — `%lld`
    /// printf-style placeholders don't apply grouping.
    private var summaryLine: Text {
        Text(
            "Stats.SummaryLine \(totalCount.formatted()) \(data.count.formatted()) \(averageCount.formatted())",
            bundle: .module
        )
    }

    /// Period sum across every bar in the window.
    private var totalCount: Int {
        data.reduce(0) { $0 + $1.count }
    }

    /// 7-day mean, rounded to the nearest integer. Rounding matters for
    /// water — a single 6-log day in a 7-day window has a truncated mean
    /// of 0 ("Avg 0" feels like nothing logged) but rounds to 1, which
    /// reads as "you did something this week." Steps numbers are large
    /// enough that the rounding choice is invisible.
    private var averageCount: Int {
        guard !data.isEmpty else { return 0 }
        return Int((Double(totalCount) / Double(data.count)).rounded())
    }

    private var chart: some View {
        Chart(data) { dayCount in
            BarMark(
                x: .value("Day", date(for: dayCount.day), unit: .day),
                y: .value("Count", dayCount.count)
            )
            .foregroundStyle(.tint)
            // VoiceOver reads each bar as "Tuesday, May 14: 1,234"; the card's
            // header supplies the metric (Steps / Water).
            .accessibilityLabel(Text(date(for: dayCount.day), format: .dateTime.weekday(.wide).month(.wide).day()))
            .accessibilityValue(Text(verbatim: dayCount.count.formatted()))
            .annotation(position: .top, alignment: .center) {
                if dayCount.count > 0 {
                    Text(dayCount.count.formatted())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        // Count is already in the bar's accessibilityValue —
                        // hide the visual annotation so VoiceOver doesn't repeat it.
                        .accessibilityHidden(true)
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { value in
                if let date = value.as(Date.self) {
                    AxisValueLabel {
                        Text(date, format: .dateTime.weekday(.abbreviated))
                            .font(.caption2)
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 160)
        .animation(reduceMotion ? nil : .default, value: data)
    }

    /// `DayKey` → `Date` (start-of-day) for the chart x-axis. View-layer
    /// helper — `Calendar.current` is fine here since the chart renders
    /// in the user's locale; reducer-side calendar use is the testable
    /// path.
    private func date(for day: DayKey) -> Date {
        var components = DateComponents()
        components.year = day.year
        components.month = day.month
        components.day = day.day
        return Calendar.current.date(from: components) ?? .distantPast
    }
}

struct ConnectAppleHealthPrompt: View {

    let onConnect: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart.text.square")
                .font(.system(size: 48, weight: .regular))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Text("Stats.ConnectHealth.Title", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Stats.ConnectHealth.Message", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onConnect) {
                Text("Stats.ConnectHealth.CTA", bundle: .module)
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 12)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .padding(.top, 4)
            .accessibilityIdentifier(AccessibilityID.Stats.connectHealth)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}
