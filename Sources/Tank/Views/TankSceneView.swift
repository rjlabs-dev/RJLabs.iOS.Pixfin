import Models
import Progression
import SharedUI
import SwiftUI

/// Static placeholder for the live aquarium scene.
///
/// The real implementation embeds a `SpriteView` rendering the SpriteKit
/// `TankScene` (creature animation, water shader, decor sprites) — that work
/// is deferred to a later iteration. This placeholder shows a theme-tinted
/// gradient backdrop, a centered SF Symbol creature representation sized by
/// the current water segment / creature stage, and a subtle TODO marker so
/// it's obvious this is a v1 placeholder.
///
/// TODO: replace with `SpriteView(scene: TankScene(state: ...))` once the
/// SpriteKit pipeline lands.
struct TankSceneView: View {

    let tank: Tank
    let waterSegment: Int   // 0...5

    var body: some View {
        ZStack {
            backdrop
            creature
            todoMarker
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 240, idealHeight: 280)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var backdrop: some View {
        LinearGradient(
            colors: tank.companionSpecies.theme.galleryGradientColors,
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var creature: some View {
        Image(systemName: tank.companionSpecies.symbolPlaceholder)
            .font(.system(size: creatureSize, weight: .regular))
            .foregroundStyle(.white)
            .symbolRenderingMode(.hierarchical)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
            .accessibilityLabel(Text(tank.companionName))
    }

    /// Creature size scales with water segment to give a "growing" feel even
    /// without animation. Stage1 (smallest) at segment 0, stage5 (largest) at
    /// segment 5.
    private var creatureSize: CGFloat {
        let stage = ProgressionBudgets.creatureStage(forWaterSegment: waterSegment)
        switch stage {
        case .stage1: return 56
        case .stage2: return 72
        case .stage3: return 92
        case .stage4: return 116
        case .stage5: return 140
        }
    }

    private var todoMarker: some View {
        VStack {
            Spacer()
            HStack {
                Text("Tank.Scene.Placeholder.Marker", bundle: .module)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background {
                        Capsule().fill(.black.opacity(0.25))
                    }
                Spacer()
            }
            .padding(12)
        }
    }
}
