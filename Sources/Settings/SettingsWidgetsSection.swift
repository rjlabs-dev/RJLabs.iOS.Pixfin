import AppDependencies
import Models
import SharedUI
import SwiftUI
import WidgetKit
import Widgets

/// The top of Settings: the reader's own tank as their home-screen widget draws it, the medium
/// widget and then the small one, under a Widgets header with "How to add" at its end.
///
/// **The real widget, drawn live.** Each is `TankWidgetShowcase`, the shipped `TankWidgetView`
/// composed outside WidgetKit, so neither can show a widget the Home Screen would not. It is
/// drawn from the running tank, its steps and today's walk through the projection the widget's
/// own snapshot is built with (`WatchTankSnapshot.make`, which `WatchSyncFeature` writes to the
/// file the widget reads): the creature at its stage, its name and day, the tank's bar and
/// today's walk. The three slices are observed (`SettingsFeature.State`), so a step delivery, a
/// stage-up, a rename or a finished tank reaches it while it is on screen, and its day turns
/// over at midnight, where the widget's own timeline turns it (`SettingsWidgetClock`).
///
/// **First on the screen, so it is in view the moment Settings opens**, on the iPhone 12 mini
/// too, with nothing scrolled: the header and the widgets end about 210 pt under the navigation
/// bar, and the mini shows well over 500 pt between that bar and its tab bar.
///
/// **At the 12 mini's canvases on every device**, 155 pt square and 329 x 155 pt, Apple's sizes
/// for the two families on a 375 x 812 pt screen: one size everywhere keeps the section the
/// same height on every phone. Of the iPhones iOS 26 runs on, only the SE's widgets are
/// smaller, at 148 pt, and the widget's layouts are drawn down to those. Never scaled, since
/// `scaleEffect` would rasterise the widget soft.
///
/// **The medium one first, because it is the one with the numbers.** The small widget draws the
/// name and the day over today's ring and the tank's bar; the medium one adds the stage, the
/// tank's steps and today's count and time left. At 329 pt it fits whole inside the 12 mini's
/// 335 pt between the margins, so every figure is in view on arrival, and the small one after
/// it runs past the screen's edge: the row scrolls, which says there is more than one size. On
/// an iPad both fit.
///
/// **A tap on either opens the how-to**, as "How to add" does: nothing inside an app can put a
/// widget on the Home Screen, and the tap is the reader saying they want it there. These are
/// the screen's only doors to it: the Help section's "How to add a widget" row, which opened the
/// same sheet further down, went when this section came.
///
/// **VoiceOver reads each as its size**, with a hint that it shows how to add it. What it draws
/// is the tank, which the Home tab says in full.
struct SettingsWidgetsSection: View {

    let tank: Tank?
    let currentLifetimeSteps: Int
    let dailyWalk: DailyWalk?
    /// The day the widgets are drawn for: pinned by the snapshot tests, so a baseline's day
    /// counter is the same whenever it is recorded, and `nil` in the app, where the widgets
    /// keep the clock.
    let pinnedDate: Date?
    let onHowToAdd: () -> Void
    let onWidgetTapped: (WidgetFamilyKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.headerSpacing) {
            header
            widgets
        }
    }

    /// "Widgets", read as a heading like every section's, and "How to add" at the other end.
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            SettingsSectionHeader(text: Text("Settings.Section.Widgets", bundle: .module))
            Spacer(minLength: 0)
            Button(action: onHowToAdd) {
                Text("Settings.Widgets.HowToAdd", bundle: .module)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    // A taller target than its line of text, without a taller gap to the
                    // widgets: the padding comes out of the spacing under the header.
                    .padding(.vertical, Metrics.linkPadding)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            // The two words lean on the header beside them. VoiceOver reads the link on its
            // own, so it says the whole of it: "How to add a widget".
            .accessibilityLabel(Text("Settings.Widgets.HowToAdd.Accessibility", bundle: .module))
            .accessibilityIdentifier(AccessibilityID.Settings.widgetsHowToAdd)
        }
        // The other sections' headers' inset, so every header on the screen lines up.
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var widgets: some View {
        if let pinnedDate {
            row(on: pinnedDate)
        } else {
            TimelineView(SettingsWidgetClock()) { context in
                row(on: context.date)
            }
        }
    }

    /// Both widgets, drawing the tank as it stands on `date`.
    private func row(on date: Date) -> some View {
        let entry = TankWidgetEntry(
            date: date,
            snapshot: Self.snapshot(
                tank: tank,
                currentLifetimeSteps: currentLifetimeSteps,
                dailyWalk: dailyWalk,
                on: date
            )
        )
        return ScrollView(.horizontal) {
            HStack(spacing: Metrics.spacing) {
                ForEach(Size.allCases, id: \.self) { size in
                    SettingsWidgetTile(entry: entry, size: size) {
                        onWidgetTapped(size.kind)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        // Out to the screen's edges, starting where the cards below start: a widget the edge
        // cuts off reads as one to scroll to, where one the page's margin cut off would read
        // as clipped.
        .contentMargins(.horizontal, SettingsScreenContent.horizontalMargin, for: .scrollContent)
        .padding(.horizontal, -SettingsScreenContent.horizontalMargin)
    }

    /// The tank as the widget draws it on `date`: the widget's own snapshot, from the same
    /// slices through the same projection, so its day counter and today's walk are that day's,
    /// and the creature, its stage and the bar are the tank's as they stand.
    ///
    /// No lifetime counters: no family of the widget draws them.
    ///
    /// `nonisolated` because it is pure, and a `View`'s statics are otherwise the main actor's.
    nonisolated static func snapshot(
        tank: Tank?,
        currentLifetimeSteps: Int,
        dailyWalk: DailyWalk?,
        on date: Date
    ) -> WatchTankSnapshot {
        WatchTankSnapshot.make(
            tank: tank,
            currentLifetimeSteps: currentLifetimeSteps,
            dailyWalk: dailyWalk,
            creaturesRaised: 0,
            daysActive: 0,
            now: date
        )
    }
}

extension SettingsWidgetsSection {

    /// The sizes the section draws, in its order: the medium widget, then the small one.
    enum Size: CaseIterable, Hashable {
        case medium
        case small

        var family: WidgetFamily {
            switch self {
            case .small:  .systemSmall
            case .medium: .systemMedium
            }
        }

        /// The family as analytics names it, on the tap's event.
        var kind: WidgetFamilyKind {
            switch self {
            case .small:  .systemSmall
            case .medium: .systemMedium
            }
        }

        /// The family's canvas on the iPhone 12 mini's 375 x 812 pt screen, from Apple's
        /// widget guidance.
        var canvas: CGSize {
            switch self {
            case .small:  CGSize(width: 155, height: 155)
            case .medium: CGSize(width: 329, height: 155)
            }
        }

        /// What VoiceOver calls the widget: its size.
        var labelKey: LocalizedStringKey {
            switch self {
            case .small:  "Settings.Widgets.Small"
            case .medium: "Settings.Widgets.Medium"
            }
        }

        var accessibilityIdentifier: String {
            switch self {
            case .small:  AccessibilityID.Settings.widgetPreviewSmall
            case .medium: AccessibilityID.Settings.widgetPreviewMedium
            }
        }
    }

    enum Metrics {
        /// Between the two widgets.
        static let spacing: CGFloat = 12
        /// Roughly a home-screen widget's radius, the one the app's other drawings of the
        /// widget take.
        static let cornerRadius: CGFloat = 24
        /// Above and below "How to add".
        static let linkPadding: CGFloat = 6
        /// Between the header and the widgets: every section's 8 pt under its header, less the
        /// link's padding, which already stands between them.
        static let headerSpacing: CGFloat = 8 - linkPadding
    }
}

/// One widget: the shipped widget view at its family's canvas, cut to a widget's corners, and
/// a button that opens the how-to.
private struct SettingsWidgetTile: View {

    let entry: TankWidgetEntry
    let size: SettingsWidgetsSection.Size
    let onTap: () -> Void

    @Environment(\.pixelLength) private var pixelLength

    /// Spelled out because the private environment property above would otherwise make the
    /// memberwise initializer private, out of reach of the section.
    init(entry: TankWidgetEntry, size: SettingsWidgetsSection.Size, onTap: @escaping () -> Void) {
        self.entry = entry
        self.size = size
        self.onTap = onTap
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsWidgetsSection.Metrics.cornerRadius, style: .continuous)
        Button(action: onTap) {
            TankWidgetShowcase(entry: entry, family: size.family)
                // The widget's own look whatever the screen's, as on the Home Screen: its type
                // is white over its journey's dark palette.
                .environment(\.colorScheme, .dark)
                // Held to the default text size, so the widget's words cannot outgrow a canvas
                // that does not grow with them.
                .dynamicTypeSize(...DynamicTypeSize.large)
                .frame(width: size.canvas.width, height: size.canvas.height)
                .clipShape(shape)
                // A hairline edge. It is lost on the dark water in Light mode, and in Dark mode
                // it is what keeps the tile's darkest corners apart from the black around them.
                .overlay {
                    shape.strokeBorder(.separator, lineWidth: pixelLength)
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(size.labelKey, bundle: .module))
        .accessibilityHint(Text("Settings.Widgets.Hint", bundle: .module))
        .accessibilityIdentifier(size.accessibilityIdentifier)
    }
}

/// When the widgets at the top of Settings are drawn: as they appear, then at each local
/// midnight after that, where the widget's own timeline turns its day over
/// (`TankWidgetProvider.nextLocalMidnight`). Held on screen past midnight they would otherwise
/// keep yesterday's day counter, and yesterday's steps as today's walk.
///
/// A timeline in the view rather than a clock in `SettingsFeature.State`, as the tank keeps
/// one: the drawing is the only thing on this screen with a day in it, and nothing the reducer
/// decides depends on the day.
struct SettingsWidgetClock: TimelineSchedule {

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> UnfoldFirstSequence<Date> {
        sequence(first: startDate) { TankWidgetProvider.nextLocalMidnight(after: $0) }
    }
}
