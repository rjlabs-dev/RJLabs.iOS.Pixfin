import SwiftUI

/// A marker's pointer on a scale: a small triangle pointing at the bar - down from above it, or up
/// from below.
///
/// The Progress tab's Activity level points at the reader's band and the plan's with it, and the
/// plan's scale (`WalkPlanTargetScale`) at the plan's goal and its target. A pointer outside the bar
/// never covers another, however close the two numbers are, and never has to stand out against the
/// colour of the bar it would otherwise sit on.
public struct ScalePointer: Shape {

    private let pointsDown: Bool

    public init(pointsDown: Bool) {
        self.pointsDown = pointsDown
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointsDown {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}
