import Diver
import Foundation
import SharedUI
import SwiftUI
import Testing

@testable import Tank

/// The tap tip's ghost finger: one tap, over before the tip's line goes. The line's wait is the
/// reducer's (`diverLineWait`: the reveal's reading time and the hold), counted from the line
/// changing; the finger waits for the line to come in on the tank, which also waits out the
/// diver's arrival, so the hold has to cover that too.
@MainActor
struct TankDiverTapHintTests {

    @Test("the finger's timeline is as long as its stated duration")
    func timelineMatchesDuration() {
        let timeline = KeyframeTimeline(initialValue: TankDiverTapHint.Values()) {
            TankDiverTapHint.keyframes()
        }
        #expect(abs(timeline.duration - TankDiverTapHint.duration) < 0.001)
    }

    @Test("the finger starts and ends invisible, still, and the diver unsquashed")
    func timelineStartsAndEndsAtRest() {
        let timeline = KeyframeTimeline(initialValue: TankDiverTapHint.Values()) {
            TankDiverTapHint.keyframes()
        }
        for time in [0, TankDiverTapHint.duration] {
            let values = timeline.value(time: time)
            #expect(abs(values.opacity) < 0.001)
            #expect(abs(values.squash) < 0.001)
            #expect(abs(values.press - 1) < 0.001)
        }
    }

    @Test("it taps once: the fingertip touches the faceplate a single time")
    func tapsOnce() {
        let timeline = KeyframeTimeline(initialValue: TankDiverTapHint.Values()) {
            TankDiverTapHint.keyframes()
        }
        var touches = 0
        var touching = false
        for frame in 0...1200 {
            let values = timeline.value(time: Double(frame) / 1000)
            let now = values.hover < 0.05
            if now, !touching { touches += 1 }
            touching = now
        }
        #expect(touches == 1)
        let atTouch = timeline.value(time: TankDiverTapHint.touch)
        #expect(atTouch.hover < 0.05)
        #expect(atTouch.opacity > 0.9)
    }

    @Test(
        "the finger is gone before the tip's line goes, in every language",
        arguments: ["en", "en-GB", "de", "es", "fr", "it", "pt-BR", "ja", "zh-Hans", "zh-Hant"]
    )
    func finishesWithinTheTipsHold(language: String) {
        let words = RevealedWords(DiverLine.tapTip.text(locale: Locale(identifier: language)))
        let finger = TankDiverTapHint.lineIn(words) + .seconds(TankDiverTapHint.lead + TankDiverTapHint.duration)
        let line = Duration.seconds(
            WordRevealRenderer.readingTime(words: words.count, reveals: true, reduceMotion: false)
                + TankFeature.diverHold
        )
        #expect(finger < line)

        // Under Reduce Motion the line is drawn whole at once and the finger only waits its beat.
        let stillLine = Duration.seconds(
            WordRevealRenderer.readingTime(words: words.count, reveals: false, reduceMotion: true)
                + TankFeature.diverHold
        )
        #expect(Duration.seconds(TankDiverTapHint.lead + TankDiverTapHint.duration) < stillLine)
    }
}
