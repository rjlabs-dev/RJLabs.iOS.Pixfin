import SharedUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - The page

/// Page one: an iPhone drawn in code turning through Pixfin's tank, Progress tab and Gallery on a
/// wheel, three dots under it, and a label and headline under those that crossfade as it turns.
/// Get started and the way out for somebody who already pays are in the shell's pinned bar below.
///
/// **On an iPad it is an iPad** (`device`): the reader's own kind of device, drawn round the app's
/// iPad layouts - its tab bar across the top, the Progress tab and the Gallery at their tops under
/// their large titles - and under the iPad's status bar, with today's date in it. Everything that
/// differs by device goes through `MockupDevice` and `OnboardingConceptChrome`, which is where the
/// next device joins.
///
/// **The reference app's first page, measured off its recording.** The phone stands on a wheel
/// whose hub is far below it and turns every two and a half seconds, always the same way round:
/// the phone swings out down and to the left while the next swings in from the right and settles
/// upright (`OnboardingConceptCarousel`). The words under it crossfade in place as it starts.
///
/// **No haptic, by product call.** The reference taps as each slide's words appear, and this page
/// did too at first.
///
/// **Water above, ground below.** The tour's water runs behind the top of the page, and a wide
/// crest of the page's own ground rises under the phone, crossing it a quarter of the way up from
/// its foot, and runs on down under the pinned bar, so the words and the buttons sit on a plain
/// ground as the reference's do (`OnboardingConceptGround`). The ground is the page's, so it
/// slides away with the page.
///
/// **The wheel turns by itself only while somebody can watch it without being led around by
/// it**: in the foreground, and with VoiceOver off. Its turning is an effect the page's view holds
/// (`runCarousel`), so it stops when the view goes. Under VoiceOver the words are one element that
/// a swipe up or down turns a slide either way (`onStep`), and under Reduce Motion the phone does
/// not swing - its screen crossfades instead - while the words and the dots stay as they are. At
/// accessibility text sizes the phone and dots are dropped and the words scroll, as page one
/// dropped its picture there before.
///
/// **Values rather than the store**, as the tour's other pages take theirs, so the page's layout
/// can be measured and drawn in tests with the controls it really sits over.
struct OnboardingConceptScreen: View {

    /// How many times the wheel has turned on this visit (`OnboardingFeature.State.conceptTurns`).
    let turns: Int
    /// Holds the device still, crossfading its screen instead of swinging it.
    let reduceMotion: Bool
    /// The moment the device's screens are dated from: the clock, or a snapshot's pinned day
    /// (`OnboardingScreenContent.forcedToday`).
    let now: Date
    /// The device drawn: the reader's own (`MockupDevice.current`), or a snapshot's pinned one
    /// (`OnboardingScreenContent.forcedDevice`).
    let device: MockupDevice
    /// The whole screen's height, safe areas included: the most the device may take is half of
    /// it, and the ground runs this far on under the page, past the pinned bar and the home
    /// indicator.
    let fullScreenHeight: CGFloat
    /// How far the ground runs on past the page's sides, into the screen's side safe areas: the
    /// column down the right of a folded iPhone Duo, which holds the status bar and leaves the
    /// rest of its height to the water. The ground is background, as the water is, so it fills
    /// that column too, while the device and the words stay on the page.
    var groundOutsets = OnboardingConceptGround.Outsets()
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    /// Turns the wheel for as long as the call lasts. The page's task holds it, so it ends with
    /// the view, with the app leaving the foreground, and with VoiceOver coming on.
    let runCarousel: @MainActor () async -> Void
    /// VoiceOver's swipe on the words: `true` for the next slide, `false` for the one before.
    let onStep: @MainActor (Bool) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                wordsOnly
            } else {
                OnboardingConceptLayout(
                    fullScreenHeight: fullScreenHeight,
                    device: device,
                    groundOutsets: groundOutsets
                ) {
                    OnboardingConceptGround(outsets: groundOutsets)
                    OnboardingConceptWheel(
                        turns: turns,
                        reduceMotion: reduceMotion,
                        now: now,
                        device: device,
                        outsets: groundOutsets
                    )
                    OnboardingConceptDots(turns: turns)
                    OnboardingConceptCopy(turns: turns, focusedStep: focusedStep, onStep: onStep)
                }
            }
        }
        // Restarted whenever either half changes, so the wheel stops in the background or under
        // VoiceOver and starts again, from a fresh interval, when the reader is back.
        .task(id: turnsByItself) {
            guard turnsByItself else { return }
            await runCarousel()
        }
    }

    /// Whether the wheel turns by itself: in the foreground, with VoiceOver off. A slide moving
    /// under VoiceOver's focus would read the reader something they did not ask for, so there the
    /// words turn only when swiped.
    private var turnsByItself: Bool {
        scenePhase == .active && !voiceOverEnabled
    }

    /// The page at accessibility text sizes: the words alone, on the ground, scrolling where they
    /// run long.
    private var wordsOnly: some View {
        ScrollView {
            OnboardingConceptCopy(turns: turns, focusedStep: focusedStep, onStep: onStep)
                .padding(.top, OnboardingConceptLayout.Metrics.wordsOnlyCrestTop + 32)
                .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) {
            OnboardingConceptGround(outsets: groundOutsets)
                .frame(height: fullScreenHeight * 2)
                .padding(.leading, -groundOutsets.leading)
                .padding(.trailing, -groundOutsets.trailing)
                .offset(y: OnboardingConceptLayout.Metrics.wordsOnlyCrestTop)
        }
    }
}

// MARK: - The layout

/// Page one's layout, from the bottom up: the words just above the pinned bar, the dots above
/// them, and the device in what is left, centred there and allowed up into the empty band at the
/// top of the tour, which page one draws no chrome in. The ground's crest crosses the device a
/// quarter of the way up from its foot, and the ground runs on below the page.
///
/// **Its subviews, in order**: the ground, the wheel, the dots and the words. That is also the
/// order they are drawn in, back to front, so a swinging device passes over the ground and behind
/// the words.
///
/// **The device is dropped rather than squeezed** below `Metrics.minimumDeviceHeight`: the wheel
/// and the dots are offered no height at all, which each of them draws as nothing.
///
/// **Sized by the device's own proportions** (`MockupDevice.size`): the same share of the screen
/// and the same margins whatever it is, so an iPad's squarer drawing comes out as tall as a phone's
/// would on that screen, and wider.
struct OnboardingConceptLayout: Layout {

    /// The whole screen's height, safe areas included (`OnboardingConceptScreen.fullScreenHeight`).
    let fullScreenHeight: CGFloat
    /// The device drawn, whose proportions the wheel's room is shaped to.
    let device: MockupDevice
    /// How far the ground runs on past the page's sides (`OnboardingConceptScreen.groundOutsets`).
    var groundOutsets = OnboardingConceptGround.Outsets()

    enum Metrics {
        /// The space between the words and the pinned bar's first control.
        static let bottomGap: CGFloat = 12
        /// The dots, and the space between them and the words.
        static let dotsHeight: CGFloat = 8
        static let dotsGap: CGFloat = 18
        /// The least space between the device's foot and the dots.
        static let deviceGap: CGFloat = 28
        /// How far above the page the device may rise: into the tour's top band, which page one
        /// draws nothing in, to a little below the status bar - the reference's phone starts just
        /// under it.
        static let topRise: CGFloat = 30
        /// The margin either side of a device as wide as the page allows.
        static let sideMargin: CGFloat = 24
        /// The most of the whole screen's height the device takes: a little more than the
        /// reference's, whose phone is 46% of its screen.
        static let screenShare: CGFloat = 0.5
        /// Below this the device is too small to show a screen anybody could read, and the page
        /// shows the words alone.
        static let minimumDeviceHeight: CGFloat = 220
        /// Where the ground's crest crosses the device, as a share of the device's height from its
        /// top: a quarter of the way up from its foot, as the reference's does.
        static let crestShare: CGFloat = 0.74
        /// Where the crest is with no device above it, above the dots.
        static let crestAboveDots: CGFloat = 40
        /// Where the crest is at accessibility text sizes, where the page is the words alone.
        static let wordsOnlyCrestTop: CGFloat = 16
    }

    /// Where everything goes on a page `pageSize` big, with words `copyHeight` tall.
    struct Plan: Equatable {
        /// The device's top edge, from the page's top - negative where it rises into the band.
        var deviceTop: CGFloat
        var deviceHeight: CGFloat
        /// Whether the device and the dots are drawn at all.
        var showsDevice: Bool
        var dotsTop: CGFloat
        var copyTop: CGFloat
        /// The top of the ground's crest, at the middle of the page.
        var crestTop: CGFloat
        /// How tall the ground is: from its crest to past the foot of the screen.
        var groundHeight: CGFloat
    }

    static func plan(pageSize: CGSize, copyHeight: CGFloat, fullScreenHeight: CGFloat, device: MockupDevice) -> Plan {
        let copyTop = pageSize.height - Metrics.bottomGap - copyHeight
        let dotsTop = copyTop - Metrics.dotsGap - Metrics.dotsHeight
        let lowest = dotsTop - Metrics.deviceGap
        let highest = -Metrics.topRise
        let available = max(0, lowest - highest)
        let drawing = device.size
        let byWidth = max(0, pageSize.width - 2 * Metrics.sideMargin) * drawing.height / drawing.width
        let height = min(available, fullScreenHeight * Metrics.screenShare, byWidth, drawing.height)
        let showsDevice = height >= Metrics.minimumDeviceHeight
        // Centred in the room it has, so a tall screen's spare height goes above it and below it
        // alike rather than all into the water over it.
        let deviceTop = highest + (available - height) / 2
        let crestTop = showsDevice
            ? deviceTop + height * Metrics.crestShare
            : dotsTop - Metrics.crestAboveDots
        return Plan(
            deviceTop: deviceTop,
            deviceHeight: showsDevice ? height : 0,
            showsDevice: showsDevice,
            dotsTop: dotsTop,
            copyTop: copyTop,
            crestTop: crestTop,
            groundHeight: pageSize.height - crestTop + fullScreenHeight
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let ground = subviews[0]
        let wheel = subviews[1]
        let dots = subviews[2]
        let copy = subviews[3]
        let copyHeight = copy.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        let plan = Self.plan(
            pageSize: bounds.size,
            copyHeight: copyHeight,
            fullScreenHeight: fullScreenHeight,
            device: device
        )

        func place(_ subview: LayoutSubview, top: CGFloat, height: CGFloat) {
            subview.place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + top),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
        }
        ground.place(
            at: CGPoint(x: bounds.minX - groundOutsets.leading, y: bounds.minY + plan.crestTop),
            anchor: .topLeading,
            proposal: ProposedViewSize(
                width: bounds.width + groundOutsets.leading + groundOutsets.trailing,
                height: plan.groundHeight
            )
        )
        place(wheel, top: plan.deviceTop, height: plan.deviceHeight)
        place(dots, top: plan.dotsTop, height: plan.showsDevice ? Metrics.dotsHeight : 0)
        place(copy, top: plan.copyTop, height: copyHeight)
    }
}

// MARK: - The ground

/// The ground page one's words and buttons sit on: a crest as wide as the page, rising to its top
/// at the page's middle, in the page's own background colour, filled down past the foot of the
/// screen.
///
/// **As wide as the page and the side safe areas beside it**, the folded iPhone Duo's column down
/// the right: background, as the water is, so it does not stop short of the screen's edge. No
/// wider, because the page slides sideways on its way out and a ground any wider would paint over
/// the page coming in beside it; the push travels the same extra distance
/// (`OnboardingPushTransition.width`), so the two never meet.
///
/// **Not quite the page's background in Dark mode**: a shade up from black
/// (`secondarySystemBackground`), so the drawn device, whose body is black, keeps an edge where it
/// stands on the ground.
struct OnboardingConceptGround: View {

    /// How far past the page's sides the ground runs, in points.
    struct Outsets: Equatable {
        var leading: CGFloat = 0
        var trailing: CGFloat = 0
    }

    var outsets = Outsets()

    var body: some View {
        OnboardingConceptCrest(outsets: outsets)
            .fill(Self.color)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    static var color: Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? .secondarySystemBackground : .systemBackground
        })
        #else
        Color.white
        #endif
    }
}

/// The ground's outline: its top edge a shallow curve peaking at the middle of the page's top,
/// its sides and foot the frame's. Where the frame runs past the page (`outsets`), the curve runs
/// on along the same parabola, so the peak stays over the page's middle and under the device.
struct OnboardingConceptCrest: Shape {

    var outsets = OnboardingConceptGround.Outsets()

    /// How far the crest falls from its peak to the page's edges: a tenth of the width on a phone,
    /// held at 64 pt on a wide page so an iPad's crest is no steeper than a phone's.
    static func sagitta(forWidth width: CGFloat) -> CGFloat {
        min(width * 0.1, 64)
    }

    func path(in rect: CGRect) -> Path {
        let page = CGRect(
            x: rect.minX + outsets.leading,
            y: rect.minY,
            width: max(0, rect.width - outsets.leading - outsets.trailing),
            height: rect.height
        )
        guard page.width > 0 else { return Path(rect) }
        let sagitta = Self.sagitta(forWidth: page.width)
        // The page's parabola, run on to whichever side of the frame is further from the page's
        // middle: falling `sagitta` over half the page, it falls by the square of the ratio over
        // the longer reach. Drawn symmetric about the page's middle and cut to the frame below.
        let reach = max(page.midX - rect.minX, rect.maxX - page.midX)
        let ratio = reach / (page.width / 2)
        let fall = sagitta * ratio * ratio
        var path = Path()
        path.move(to: CGPoint(x: page.midX - reach, y: rect.minY + fall))
        // A quadratic's middle is half-way between its control point and its ends' chord, so a
        // control point this far above the frame puts the curve's peak on the frame's top edge.
        path.addQuadCurve(
            to: CGPoint(x: page.midX + reach, y: rect.minY + fall),
            control: CGPoint(x: page.midX, y: rect.minY - fall)
        )
        path.addLine(to: CGPoint(x: page.midX + reach, y: rect.maxY))
        path.addLine(to: CGPoint(x: page.midX - reach, y: rect.maxY))
        path.closeSubpath()
        if outsets == .init() { return path }
        return path.intersection(Path(rect))
    }
}

// MARK: - The wheel

/// The devices on their wheel: the one on screen and one either side of it, each rotated about the
/// hub far below, so a turn swings the one on screen out to the left and the next in from the
/// right. Under Reduce Motion, one upright device whose screen crossfades instead.
///
/// **Each is `device` drawn round its screen** (`DeviceMockup`): an iPhone, or on an iPad an iPad,
/// its screens laid out the way the app lays them out there (`MockupDevice.conceptChrome`).
///
/// **Clipped to the page's width and the side safe areas beside it, and nothing else**, so a device
/// swinging down past the dots stays drawn and one swinging out runs on under a folded Duo's side
/// column, while the devices either side, off the screen at rest, can never show over the page
/// beside it as the pages slide.
/// The hub is set for the screen's width rather than the page's (`outsets`), so those neighbours
/// clear the side column too.
struct OnboardingConceptWheel: View {

    let turns: Int
    let reduceMotion: Bool
    /// The moment the devices' screens are dated from.
    let now: Date
    let device: MockupDevice
    /// How far the screen runs past the page's sides (`OnboardingConceptScreen.groundOutsets`).
    var outsets = OnboardingConceptGround.Outsets()

    var body: some View {
        GeometryReader { proxy in
            // Offered no height, the wheel draws nothing: the layout has dropped the device.
            if proxy.size.height > 1 {
                let size = OnboardingConceptCarousel.deviceSize(forHeight: proxy.size.height, device: device)
                // One reader for every device on the wheel, so the three agree on the day.
                let sample = OnboardingConceptSample(now: now)
                Group {
                    if reduceMotion {
                        stillDevice(sample: sample)
                    } else {
                        turningDevices(
                            size: size,
                            // Symmetric about the device, so the wider side's reach on both.
                            pageWidth: proxy.size.width + 2 * max(outsets.leading, outsets.trailing),
                            sample: sample
                        )
                    }
                }
                .frame(width: size.width, height: size.height)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .clipShape(OnboardingSideOutsetClip(outsets: outsets))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Three devices on the wheel, each keyed by the turn it belongs to, so a turn moves the two on
    /// screen round the hub and adds and drops the two off it where nobody can see.
    private func turningDevices(size: CGSize, pageWidth: CGFloat, sample: OnboardingConceptSample) -> some View {
        let hub = OnboardingConceptCarousel.hubDistance(device: size, pageWidth: pageWidth)
        let anchor = OnboardingConceptCarousel.hubAnchor(device: size, hubDistance: hub)
        return ZStack {
            ForEach(Array(OnboardingConceptCarousel.renderedTurns(around: turns)), id: \.self) { turn in
                DeviceMockup(device) {
                    OnboardingConceptDeviceScreen(
                        slide: OnboardingConceptSlide(turns: turn),
                        sample: sample,
                        reduceMotion: reduceMotion,
                        chrome: device.conceptChrome,
                        isCurrent: turn == turns
                    )
                }
                .rotationEffect(OnboardingConceptCarousel.angle(ofTurn: turn, at: turns), anchor: anchor)
                .transition(.identity)
            }
        }
        .animation(OnboardingConceptCarousel.turnAnimation, value: turns)
    }

    /// The device under Reduce Motion: upright and still, its screen crossfading to the next
    /// slide's.
    private func stillDevice(sample: OnboardingConceptSample) -> some View {
        let slide = OnboardingConceptSlide(turns: turns)
        return DeviceMockup(device) {
            ZStack {
                OnboardingConceptDeviceScreen(
                    slide: slide,
                    sample: sample,
                    reduceMotion: reduceMotion,
                    chrome: device.conceptChrome,
                    isCurrent: true
                )
                .id(slide)
                .transition(.opacity)
            }
        }
        .animation(OnboardingConceptCarousel.screenFade, value: turns)
    }
}

/// A clip as wide as the frame and the side safe areas beside it (`outsets`): it cuts a page's
/// content off at the screen's sides. As tall as anything drawn in it, or, for content that
/// scrolls (`reachesVertically` off), the frame's own height, so nothing scrolls out over the
/// tour's bars.
struct OnboardingSideOutsetClip: Shape {

    var outsets = OnboardingConceptGround.Outsets()
    var reachesVertically = true

    func path(in rect: CGRect) -> Path {
        let reach = reachesVertically ? max(rect.height, 1) * 4 : 0
        return Path(CGRect(
            x: rect.minX - outsets.leading,
            y: rect.minY - reach,
            width: rect.width + outsets.leading + outsets.trailing,
            height: rect.height + 2 * reach
        ))
    }
}

// MARK: - The dots

/// Three dots under the device, the slide on screen's in the accent colour. They change with the
/// words, and say nothing to VoiceOver, whose element for the slides is the words.
struct OnboardingConceptDots: View {

    let turns: Int

    static let diameter: CGFloat = 8
    static let spacing: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            // Offered no height, the dots draw nothing: the layout has dropped the device.
            if proxy.size.height > 1 {
                HStack(spacing: Self.spacing) {
                    ForEach(OnboardingConceptSlide.allCases, id: \.self) { slide in
                        Circle()
                            .fill(slide == OnboardingConceptSlide(turns: turns) ? Color.accentColor : Color(.tertiaryLabel))
                            .frame(width: Self.diameter, height: Self.diameter)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .animation(OnboardingConceptCarousel.textFade, value: turns)
        .accessibilityHidden(true)
    }
}

// MARK: - The words

/// The label and headline under the device, for the slide on screen: every slide's words laid out
/// in one place, the others transparent, so the block is always the tallest slide's height and a
/// turn crossfades the old words into the new where they stand, the reference's way.
///
/// **One element to VoiceOver**: the label, then the headline as its value, a heading, and
/// adjustable - a swipe up or down turns the wheel a slide either way and reads the new words.
/// It is where VoiceOver lands when the page arrives.
struct OnboardingConceptCopy: View {

    let turns: Int
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    let onStep: @MainActor (Bool) -> Void

    private var slide: OnboardingConceptSlide {
        OnboardingConceptSlide(turns: turns)
    }

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(OnboardingConceptSlide.allCases, id: \.self) { candidate in
                words(for: candidate)
                    .opacity(candidate == slide ? 1 : 0)
            }
        }
        .animation(OnboardingConceptCarousel.textFade, value: turns)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(slide.labelKey, bundle: .module))
        .accessibilityValue(Text(slide.headlineKey, bundle: .module))
        .accessibilityAddTraits(.isHeader)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(true)
            case .decrement: onStep(false)
            @unknown default: break
            }
        }
        .accessibilityFocused(focusedStep, equals: .concept)
        .accessibilityIdentifier(AccessibilityID.Onboarding.conceptSlides)
    }

    /// A slide's label in the accent colour over its headline, centred on the page's ground.
    private func words(for slide: OnboardingConceptSlide) -> some View {
        VStack(spacing: 10) {
            Text(slide.labelKey, bundle: .module)
                .font(.headline)
                .foregroundStyle(Color.accentColor)
            Text(slide.headlineKey, bundle: .module)
                .font(.largeTitle.bold())
                .foregroundStyle(.primary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}
