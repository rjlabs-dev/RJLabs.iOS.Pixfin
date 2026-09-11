import SwiftUI

/// The congratulation raised by a water log, shown for the ten seconds the
/// logging control is inert.
///
/// Its job is to be the thing a burst tapper's *next* tap lands on. The
/// cooldown refuses that tap silently and deliberately gives it no feedback of
/// its own, so this line — raised by the log that did land, and still standing
/// for exactly as long as the button is counting down — is what stops the dead
/// tap reading as a broken button.
///
/// In `SharedUI` because two surfaces raise it: the tank, under the water bar,
/// and the water-log sheet, under the day's count. A user who logs from the
/// sheet should be congratulated the same way and in the same words as one who
/// logs from the tank, which a per-feature copy would not survive.
///
/// Three positions rather than one line repeated, because a message seen several
/// times a day, every day of a ten-day tank, stops being read if it never
/// changes. Position is today's raw log count — the same number the "Today" pill
/// and the sheet's own header show — so the line agrees with what the user is
/// looking at.
///
/// It sets no text colour, deliberately: two of its three surfaces - the
/// water-log sheet's material card and the watch - want the ambient `.primary`,
/// while the tank sits on glass over dark water and needs white. The tank's call
/// site therefore wraps it in `sceneOverlayForegroundStyle()`, the same
/// treatment its neighbours in that slot apply to themselves. Setting a colour
/// here would have to be wrong on one surface or the other.
///
/// It is raised for every persisted log, including one past the daily allowance,
/// and the third variant is what keeps that honest: past the cap it praises the
/// *habit* and claims no tank progress, because the cap is about the tank while
/// the glass was still a glass the person drank. Nothing here may imply a daily
/// target met — the app makes no claim about how much a person should drink.
public struct WaterPraiseLine: View {

    private let position: Int
    private let tint: Color

    /// - Parameter position: today's log count for this praise, from 1.
    public init(position: Int, tint: Color = .blue) {
        self.position = position
        self.tint = tint
    }

    /// The copy for a given position. `internal` rather than private so the
    /// mapping is testable on its own - it is the one place the "past the
    /// allowance says nothing about progress" rule is actually enforced, and a
    /// wrong branch there is a claim the app is not entitled to make.
    static func praiseKey(position: Int) -> LocalizedStringKey {
        switch position {
        case ...1: "Water.Praise.First"
        case 2:    "Water.Praise.Second"
        default:   "Water.Praise.More"
        }
    }

    public var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "drop.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(Self.praiseKey(position: position), bundle: .module)
                .font(.footnote)
                .multilineTextAlignment(.leading)
                // Two lines in the longer locales, so it needs its natural
                // multi-line height rather than one truncated one.
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Tank.waterPraise)
    }
}
