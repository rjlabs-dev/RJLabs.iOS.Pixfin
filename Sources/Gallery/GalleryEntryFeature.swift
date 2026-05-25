import Analytics
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// Placeholder leaf detail view for a single archived creature.
///
/// v1.0 surface is intentionally thin: the species sprite, the user's chosen
/// name, the species/theme caption, and the per-tank stats grid. Encyclopedia
/// "did you know" facts, share-image rendering, and the optional re-render-
/// the-tank-scene toggle land later when the real `CreatureDetailFeature`
/// ships. Until then this struct stands in so the gallery's tap target has
/// somewhere to push to.
@Reducer
public struct GalleryEntryFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let record: GalleryRecord

        public init(record: GalleryRecord) {
            self.record = record
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case dismissTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case dismissed
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { _, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                return .none

            case .dismissTapped:
                return .send(.delegate(.dismissed))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.galleryEntry),
                    .track(.init(
                        id: .galleryEntryViewed,
                        properties: [
                            .tankOrdinal: .int(state.record.tankOrdinal),
                            .speciesId:   .string(state.record.species.id),
                            .theme:       .string(state.record.theme.analyticsName),
                        ]
                    )),
                ]

            case .dismissTapped:
                return [.track(.init(id: .galleryEntryDismissed))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct GalleryEntryView: View {

    @Bindable var store: StoreOf<GalleryEntryFeature>

    public init(store: StoreOf<GalleryEntryFeature>) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            GalleryEntryContent(record: store.record)
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
        }
        .background(.background)
        .navigationTitle(Text(verbatim: store.record.creatureName))
        .navigationBarTitleDisplayMode(.inline)
        .onLoad { store.send(.onLoad) }
    }
}

/// Inner content block extracted from `GalleryEntryView` so snapshot tests
/// can render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s lack of intrinsic height. Marked `internal` so
/// `@testable import Gallery` exposes it to the test target.
struct GalleryEntryContent: View {

    let record: GalleryRecord

    var body: some View {
        VStack(spacing: 24) {
            hero
            statsGrid
            comingSoonNote
        }
    }

    private var hero: some View {
        ZStack {
            LinearGradient(
                colors: record.theme.galleryGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            creatureArt
        }
        .frame(height: 240)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: record.creatureName)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
                Text(verbatim: record.species.scientificName)
                    .font(.subheadline.italic())
                    .foregroundStyle(.white.opacity(0.85))
                    .shadow(radius: 2)
            }
            .padding(20)
        }
    }

    /// The matured-stage sprite over the gradient. Falls back to the
    /// species' SF Symbol when that stage's imageset hasn't shipped.
    @ViewBuilder
    private var creatureArt: some View {
        if let mature = record.species.growthStages.last,
           let art = record.species.image(.stage(mature)) {
            art
                .resizable()
                .scaledToFit()
                .padding(32)
        } else {
            Image(systemName: record.species.symbolPlaceholder)
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private var statsGrid: some View {
        HStack(spacing: 12) {
            StatCell(
                value: String(record.daysToComplete),
                labelKey: "Gallery.Entry.Stats.Days"
            )
            StatCell(
                value: String(record.totalSteps),
                labelKey: "Gallery.Entry.Stats.Steps"
            )
            StatCell(
                value: String(record.totalWaterLogs),
                labelKey: "Gallery.Entry.Stats.WaterLogs"
            )
        }
    }

    private var comingSoonNote: some View {
        // Placeholder copy until the real detail surface ships — encyclopedia
        // facts, share-image rendering, and the tank-scene re-render toggle.
        Text("Gallery.Entry.ComingSoon", bundle: .module)
            .font(.footnote)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
            .padding(.top, 12)
    }
}

private struct StatCell: View {
    let value: String
    let labelKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: value)
                .font(.title2.bold())
                .monospacedDigit()
            Text(labelKey, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
