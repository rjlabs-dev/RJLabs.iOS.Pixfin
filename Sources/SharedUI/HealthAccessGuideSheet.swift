#if os(iOS)
import SwiftUI
import UIKit

/// How to let Pixfin read steps once Apple's Health sheet has been answered, and a button to
/// the place where that is done.
///
/// **Why a guide rather than a link.** Health's permission sheet shows once: after it has
/// been answered, a new request does nothing, and nothing in the system reports a later
/// change. The only way back is a switch in iOS, six taps from where any link can land. The
/// prompts used to open the Health app and name that path in a sentence, which a reader had to
/// remember across the app switch. Here each tap is a card of its own, read before leaving, and
/// the button goes on to iOS Settings.
///
/// **Every step carries a picture of the screen it happens on**, as the widget how-to's do: an
/// iPhone drawn in code (`PhoneMockup`) around iOS Settings at that moment
/// (`HealthSettingsMockup`), with a finger on the thing to tap, in a card above the step's
/// words. The path is iOS 27's, taken off a recording: `openSettingsURLString` lands on
/// Pixfin's own page, which has no Health row, so the reader goes back to Apps, searches for
/// Health, then Data Access & Devices, Pixfin, Steps, and Full Access. Full rather than Limited,
/// because Limited reads only from the day access was first asked for, and the plan is set from
/// the week before it. The words in bold are iOS 27's own, taken from the simulator runtime's
/// strings in each language, because a step that names a row the reader cannot find is worse
/// than none.
///
/// **On an iPad the pictures are of an iPad** (`PadMockup`), around iPadOS 27's Settings measured
/// off a recording of the Simulator's iPad Pro 13-inch (`PadHealthSettingsMockup`). Settings keeps
/// its sections in a list down the left there, so the first step taps Apps in that list, where
/// the phone goes back from Pixfin's page, and its words change with it (their `.Pad` key); the
/// other five say the same on both. Each picture names the device it draws (`Picture.device`), and
/// the sheet takes the steps for the reader's own (`MockupDevice.current(duoPosture:)`).
///
/// **On an iPhone Duo the pictures are of the Duo, folded or open as the reader holds it**
/// (`DuoHealthSettingsMockup`), and they change as it is folded or opened: the hinge is read by the
/// sheet itself (`onHingePostureChange`). Folded, Settings is the phone's with its back button and
/// status in a column down the right; open, it is an iPad's, its sections in a sidebar, but it
/// opens on Pixfin's own page as a phone's does, so the steps say the phone's words on both.
///
/// **Store-less**, like the widget how-to: it has nothing to decide. The presenter owns the one
/// thing it does - `onGoToSettings`, which reports the tap, takes the sheet down and opens
/// Settings - so each surface counts its own. Coming back needs no help from here: every
/// surface that presents it already re-reads Health access on the return to the foreground.
public struct HealthAccessGuideSheet: View {

    let onGoToSettings: () -> Void

    /// The device the steps are for, when it is not the reader's own: `nil` draws the reader's.
    let fixedDevice: MockupDevice?

    /// The posture an iPhone Duo's hinge reports, `nil` on every other device.
    @State private var duoPosture: DuoPosture?

    @Environment(\.dismiss) private var dismiss

    public init(onGoToSettings: @escaping () -> Void) {
        self.fixedDevice = nil
        self.onGoToSettings = onGoToSettings
    }

    /// The sheet with its steps for `device`, whatever the device it runs on.
    init(device: MockupDevice, onGoToSettings: @escaping () -> Void) {
        self.fixedDevice = device
        self.onGoToSettings = onGoToSettings
    }

    /// The device the steps are for: the reader's own, whose screens the pictures draw.
    private var device: MockupDevice {
        fixedDevice ?? .current(duoPosture: duoPosture)
    }

    /// Pixfin's own page in iOS Settings, where the path starts.
    public static var settingsURL: URL? {
        URL(string: UIApplication.openSettingsURLString)
    }

    /// The steps on the reader's device.
    private var deviceSteps: [Step] {
        Self.steps(on: device)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("HealthAccessGuide.Title", bundle: .module)
                            .font(.largeTitle.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text("HealthAccessGuide.Subtitle", bundle: .module)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, 4)

                    ForEach(deviceSteps.indices, id: \.self) { index in
                        HealthAccessGuideStepCard(number: index + 1, step: deviceSteps[index])
                    }

                    HealthAccessGuideReturnCard(number: deviceSteps.count + 1)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.HealthAccessGuide.root)
            // Pinned, so the button is on screen however far the steps are scrolled.
            .safeAreaInset(edge: .bottom) {
                Button {
                    onGoToSettings()
                } label: {
                    Label {
                        Text("HealthAccessGuide.CTA", bundle: .module)
                    } icon: {
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .glassProminentButtonStyle()
                .controlSize(.large)
                .accessibilityIdentifier(AccessibilityID.HealthAccessGuide.goToSettings)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier(AccessibilityID.HealthAccessGuide.close)
                }
            }
        }
        .onHingePostureChange { duoPosture = $0 }
        // iPad: full-page card instead of the small default sheet (iPhone unaffected). Applied
        // here so every presenter - onboarding, the tank, Progress and Settings - inherits it.
        .presentationSizing(.page)
    }
}

extension HealthAccessGuideSheet {

    /// One step: what to do, under a picture of the screen it happens on.
    struct Step {

        /// The step's words: their key in this target's catalog.
        let key: String
        let picture: Picture

        var textKey: LocalizedStringKey {
            LocalizedStringKey(key)
        }
    }

    /// A picture of the screen a step happens on: Settings at one moment of the path, on an iPhone
    /// (`HealthSettingsMockup`), on an iPad (`PadHealthSettingsMockup`) or on an iPhone Duo, folded
    /// or open (`DuoHealthSettingsMockup`).
    enum Picture: Hashable, CaseIterable {
        case phone(HealthSettingsMockup.Moment)
        case pad(PadHealthSettingsMockup.Moment)
        case duo(DuoPosture, HealthSettingsMockup.Moment)

        static var allCases: [Picture] {
            HealthSettingsMockup.Moment.allCases.map(Picture.phone)
                + PadHealthSettingsMockup.Moment.allCases.map(Picture.pad)
                + DuoPosture.allCases.flatMap { posture in
                    HealthSettingsMockup.Moment.allCases.map { Picture.duo(posture, $0) }
                }
        }

        /// The device the picture draws.
        var device: MockupDevice {
            switch self {
            case .phone:          .iPhone
            case .pad:            .iPad
            case .duo(.folded, _): .iPhoneDuoFolded
            case .duo(.open, _):   .iPhoneDuoOpen
            }
        }

        /// The stretch of the device's height the picture keeps, as shares of it from the top.
        var visibleRange: ClosedRange<CGFloat> {
            switch self {
            case .phone(let moment):             moment.visibleRange
            case .pad(let moment):               moment.visibleRange
            case .duo(let posture, let moment):  DuoHealthSettingsMockup.Metrics.visibleRange(moment, posture)
            }
        }

        /// Where the picture's finger is, on the device's screen.
        var touchPoint: CGPoint {
            switch self {
            case .phone(let moment):             moment.touchPoint
            case .pad(let moment):               moment.touchPoint
            case .duo(let posture, let moment):  DuoHealthSettingsMockup.Metrics.touchPoint(moment, posture)
            }
        }

        /// The screen, laid out at the device's own size.
        @MainActor @ViewBuilder
        var screen: some View {
            switch self {
            case .phone(let moment):             HealthSettingsMockup(moment: moment)
            case .pad(let moment):               PadHealthSettingsMockup(moment: moment)
            case .duo(let posture, let moment):  DuoHealthSettingsMockup(posture: posture, moment: moment)
            }
        }
    }

    /// The steps on `device`, in order, one action each.
    ///
    /// **An iPad's differ in their pictures and in the first step's words**: Settings keeps its
    /// sections in a list on the left there, so the reader taps Apps in it (`.Pad` on step 1)
    /// where a phone goes back to it from Pixfin's own page. The other five say the same on both.
    /// A Duo's draw the Duo in the posture it is held, and say the phone's words: folded or open,
    /// Settings opens there on Pixfin's own page, and its back button leads to Apps.
    static func steps(on device: MockupDevice) -> [Step] {
        switch device {
        case .iPhoneDuoFolded:
            duoSteps(.folded)
        case .iPhoneDuoOpen:
            duoSteps(.open)
        case .iPhone:
            [
                Step(key: "HealthAccessGuide.Step.Back", picture: .phone(.pixfinSettings)),
                Step(key: "HealthAccessGuide.Step.Search", picture: .phone(.appsSearch)),
                Step(key: "HealthAccessGuide.Step.DataAccess", picture: .phone(.healthSettings)),
                Step(key: "HealthAccessGuide.Step.App", picture: .phone(.sources)),
                Step(key: "HealthAccessGuide.Step.Steps", picture: .phone(.pixfinHealth)),
                Step(key: "HealthAccessGuide.Step.FullAccess", picture: .phone(.stepsAccess)),
            ]
        case .iPad:
            [
                Step(key: "HealthAccessGuide.Step.Back.Pad", picture: .pad(.landing)),
                Step(key: "HealthAccessGuide.Step.Search", picture: .pad(.appsSearch)),
                Step(key: "HealthAccessGuide.Step.DataAccess", picture: .pad(.healthSettings)),
                Step(key: "HealthAccessGuide.Step.App", picture: .pad(.sources)),
                Step(key: "HealthAccessGuide.Step.Steps", picture: .pad(.pixfinHealth)),
                Step(key: "HealthAccessGuide.Step.FullAccess", picture: .pad(.stepsAccess)),
            ]
        }
    }

    /// A Duo's steps in `posture`: the phone's words, over pictures of the Duo.
    private static func duoSteps(_ posture: DuoPosture) -> [Step] {
        steps(on: .iPhone).map { step in
            guard case .phone(let moment) = step.picture else { return step }
            return Step(key: step.key, picture: .duo(posture, moment))
        }
    }
}

/// A step with a picture of the screen it happens on: the device above the step's words, in a
/// card with the step's number in its corner.
///
/// **The widget how-to's card, at its proportions** (`MockupDevice.guidePictureWidth(in:)`): a
/// phone takes 46% of the sheet's width, at most 240 pt, which keeps a row of Settings readable
/// without the phone crowding the words, an iPad and an open Duo 72%, at most 520 pt, and a folded
/// Duo 60%, at most 300 pt.
private struct HealthAccessGuideStepCard: View {

    let number: Int
    let step: HealthAccessGuideSheet.Step

    var body: some View {
        // The number comes first so VoiceOver reads it before the step's words.
        ZStack(alignment: .topLeading) {
            HealthAccessGuideStepNumber(number: number)
                .padding(16)

            VStack(spacing: 20) {
                DeviceMockup(step.picture.device, visibleRange: step.picture.visibleRange) {
                    step.picture.screen
                }
                .containerRelativeFrame(.horizontal) { length, _ in
                    step.picture.device.guidePictureWidth(in: length)
                }

                Text(step.textKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        // One element, read as "1, <instruction>". The device is hidden.
        .accessibilityElement(children: .combine)
    }
}

/// The last step, with no screen to show: Pixfin's icon beside the words that send the reader
/// back.
private struct HealthAccessGuideReturnCard: View {

    let number: Int

    var body: some View {
        HStack(spacing: 16) {
            HealthAccessGuideStepNumber(number: number)
            Image.pixfinAppIcon
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            Text("HealthAccessGuide.Step.Return", bundle: .module)
                .font(.body)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}

/// A step's number, in a circle of the tint, as the widget how-to numbers its steps.
private struct HealthAccessGuideStepNumber: View {

    let number: Int

    var body: some View {
        ZStack {
            Circle()
                .fill(.tint.opacity(0.15))
                .frame(width: 40, height: 40)
            Text(verbatim: "\(number)")
                .font(.headline)
                .foregroundStyle(.tint)
        }
    }
}
#endif
