# Pixfin — TCA Feature Authoring Guide

> Conventions every feature in Pixfin must follow. Pair this with [STACK.md](STACK.md) §4 (per-feature SPM targets) and §12 (naming conventions).

---

## 1. The five rules

Every feature in Pixfin must obey these. The rest of the document explains how.

1. **Stored properties in `State` are `internal` (default access).** Sibling features in the same package can read but only the reducer body inside the feature mutates them. Tests reach state directly via `@testable import`. No `fileprivate` wall — it broke `TestStore`'s exhaustive `send/receive { $0.foo = ... }` style without buying real encapsulation, since cross-feature isolation already comes from per-feature SPM targets (STACK.md §4).
2. **A parent never writes to child state directly.** It calls a `mutating` reduce method the child exposes, or it presents/dismisses the child via `@Presents`. Convention, enforced in code review — the access modifier alone doesn't stop it.
3. **A child talks to its parent only through `case delegate(Delegate)`.** Children never import or read parent state. Delegate cases name *what happened* in the child's vocabulary, not what the parent should do.
4. **Navigation stacks are their own feature.** A `*NavigationStackFeature` owns a `Path` enum + the root feature's state, and is the only place that intercepts cross-screen delegate actions.
5. **Side effects live in `@Dependency` clients** — `*Repository` for data, `*Mapper` for translation, `*Service` for orchestration of platform APIs. Reducers never call them inline; they always go through `.run`.

---

## 2. Anatomy of a feature

Every feature is one Swift file: `<Name>Feature.swift`. It declares one `@Reducer` struct containing `State`, `Action`, optionally `Delegate`, the `@Dependency` declarations, and the `body`. The accompanying SwiftUI `View` lives in the same file (`<Name>View`). Split into `+State` / `+Action` extensions only when the file passes ~600 lines.

```swift
import ComposableArchitecture
import SwiftUI

@Reducer
struct WaterLogFeature {

    @ObservableState
    struct State: Hashable {
        // 1. Identity / configuration — let
        let entryDate: Date

        // 2. Loaded data — var
        var todaysEntries: [HydrationEntry]
        var isLoading: Bool

        // 3. Editable form fields — var
        var draftAmountML: Int
        var isAmountValid: Bool

        // 4. Presented children — @Presents var
        @Presents var paywall: PaywallFeature.State?

        // 5. Inline alerts — embedded reducers
        var errorAlert = ErrorAlert.State()

        // 6. Derived/computed
        var canSave: Bool { isAmountValid && draftAmountML > 0 }

        // 7. The init is the public surface for parent construction
        init(entryDate: Date = Date()) {
            self.entryDate = entryDate
            self.todaysEntries = []
            self.isLoading = false
            self.draftAmountML = 0
            self.isAmountValid = true
        }

        // 8. Validation lives on State, called from the reducer
        mutating func validate() {
            isAmountValid = draftAmountML > 0 && draftAmountML <= 5_000
        }
    }

    enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case errorAlert(ErrorAlert.Action)
        case paywall(PresentationAction<PaywallFeature.Action>)

        case onLoad
        case load
        case loadComplete(Result<[HydrationEntry], Error>)
        case save
        case saveComplete(Result<HydrationEntry, Error>)

        case delegate(Delegate)
    }

    enum Delegate: Equatable {
        case saved(HydrationEntry)
        case dismissed
    }

    @Dependency(\.hydrationRepository) var hydrationRepository

    var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {
            case .onLoad, .load:
                state.isLoading = true
                return .run { [date = state.entryDate] send in
                    await send(.loadComplete(
                        Result { try await hydrationRepository.entries(on: date) }
                    ))
                }

            case .loadComplete(.success(let entries)):
                state.isLoading = false
                state.todaysEntries = entries
                return .none

            case .loadComplete(.failure(let error)):
                state.isLoading = false
                return .send(.errorAlert(.show(
                    title: L10n.Common.Error.failedToLoad,
                    message: error.localizedDescription
                )))

            case .save:
                state.validate()
                guard state.canSave else { return .none }
                state.isLoading = true
                return .run { [date = state.entryDate] send in
                    await send(.saveComplete(
                        Result { try await hydrationRepository.add(on: date) }
                    ))
                }

            case .saveComplete(.success(let entry)):
                state.isLoading = false
                return .send(.delegate(.saved(entry)))

            case .saveComplete(.failure(let error)):
                state.isLoading = false
                return .send(.errorAlert(.show(
                    title: L10n.Common.Error.saveFailed,
                    message: error.localizedDescription
                )))

            default:
                return .none
            }
        }
        .ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }
    }
}
```

The view goes immediately below the reducer in the same file. Keep it `internal` (or `public` for parents to mount it — see §11).

---

## 3. State: `internal` (default), with conventions instead of access walls

> **Stored properties in `State` are unmarked (default `internal`).** Cross-feature isolation comes from per-feature SPM targets (STACK.md §4) — sibling features can't `import OnboardingFeature` unless it's in their `dependencies:` list. We rely on the package boundary, not on `fileprivate`, for isolation.

Why default access (and not `fileprivate`):
- **`TestStore` exhaustive testing works.** Closures like `await store.send(.foo) { $0.bar = 1 }` need write access to State stored properties. `fileprivate` silently breaks this; tests have to fall back to `exhaustivity = .off` + `#expect(store.state.x == ...)` spot-checks, which is strictly weaker.
- **`@testable import` reaches state directly.** No need for a parallel layer of "test-only read accessors" duplicating every property under a different name.
- **The package boundary is the real wall.** A feature target only exports `public` symbols, so anything `internal` (the State stored properties) is invisible to other targets regardless. Adding `fileprivate` on top is a second wall *inside* the same module, which only blocks the reducer's own tests and view layer — exactly the consumers that *should* see the state.
- **Refactor safety still holds.** Renaming an `internal` property only ripples within the same target; cross-target uses are blocked by the target boundary.

Example — a detail feature loads its model, exposes form fields, and presents a child sheet:

```swift
@ObservableState
struct State: Hashable {
    let tankId: UUID
    var tank: Tank?
    var mode: ScreenMode
    var isCompleted: Bool
    // ...
    var name: String
    var startedAt: Date
    @Presents var paywall: PaywallFeature.State?
}
```

**The conventional surface on `State`:**
- `public init(...)` — used by the parent to construct child state from another target
- `public mutating` methods (see §4) — used by the parent to apply small edits to the child without going through an action round-trip
- `public func` methods that return `Effect<Action>` (see §4) — used by the parent to ask the child to do work
- Stored properties stay `internal` (unmarked). They're reachable inside the feature target (reducer body, view, tests) but invisible from sibling features.

**Convention layered on top of the compiler:**
- The reducer body is the only place that mutates state. Don't write a `mutating` helper on `State` just because you can — actions are the contract.
- Parents that need to push values into child state go through hand-picked `mutating reduce(...)` methods (§4), never raw property writes.
- These are code-review rules, not compiler rules. The fileprivate wall used to enforce convention #1 mechanically, but it broke testing in exchange — net negative.

---

## 4. Parent → child mutation: `mutating` reduce methods, not direct writes

When a parent needs to push a value into already-presented child state — for example, a navigation pop returning a `Theme` selection to a `TankFeature` form — the parent **does not** write to `state.path[id:].tankDetails.theme = theme` directly. The child's stored properties live in a different SPM target; cross-target writes aren't part of the public API surface. Even within a single target, raw property pokes from the navigation feature into a presented child's state are forbidden by convention.

Instead, the child publishes a small `mutating func reduce(...)` on `State` for the specific edit the parent is allowed to make:

```swift
@ObservableState
struct State: Hashable {
    var theme: Theme?
    // ...

    public mutating func reduce(theme: Theme?) {
        self.theme = theme
    }
}
```

The parent calls it from its own reducer:

```swift
// In TankNavigationStackFeature
case .path(.element(let id, action: .themePicker(.delegate(.selected(let theme))))):
    state.path.pop(from: id)
    guard let lastId = state.path.ids.last else { return .none }
    state.path[id: lastId, case: \.tankDetails]?.reduce(theme: theme)
    return .none
```

Same shape for "ask the child to fetch":

```swift
@ObservableState
struct State: Hashable {
    // ...
    func fetch() -> Effect<GalleryListFeature.Action> {
        .merge(.send(.loadStats), .send(.fetch))
    }
    func refreshEntitlement() -> Effect<GalleryListFeature.Action> {
        .send(.refreshEntitlement)
    }
}
```

Parent invocation:

```swift
case .settings(.path(.element(_, action: .subscription(.delegate(.subscribed))))):
    state.gallery.path = .init()
    return state.gallery.gallery.fetch().map { .gallery(.gallery($0)) }
```

**Rules of thumb:**
- The reduce method takes only the values being applied — never the whole parent's state, never the action.
- Name it after *what changes* (`reduce(address:)`, `reduce(contract:)`), not after the trigger.
- Returning `Effect<Self.Action>` is fine; the parent maps it into its own action space.
- Do **not** add a generic `mutating func reduce(_ apply: (inout Self) -> Void)`. That defeats the encapsulation.

---

## 5. Child → parent communication: the `Delegate` action

> A child feature has exactly one channel to its parent: `case delegate(Delegate)`. Anything else couples the two and prevents per-feature SPM extraction.

The pattern:

```swift
enum Action: BindableAction, Sendable {
    case binding(BindingAction<State>)
    // ... internal actions ...
    case delegate(Delegate)
}

enum Delegate: Equatable {
    case saved(HydrationEntry)
    case dismissed
    case deleted
}
```

The reducer emits delegate cases from leaf success/failure paths and **never handles them itself** — only the parent does.

```swift
case .saveComplete(.success(let entry)):
    state.isLoading = false
    return .send(.delegate(.saved(entry)))

case .deleteComplete(.success):
    state.isLoading = false
    return .send(.delegate(.deleted))
```

The parent listens at the presentation seam:

```swift
// In TankFeature, after presenting the paywall
.ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }

// In the reduce body
case .paywall(.presented(.delegate(.subscribed))):
    state.paywall = nil
    state.themePicker = .init()
    return .merge(.send(.refreshEntitlement), .send(.loadGatedThemes))
```

**Naming `Delegate` cases — non-negotiable rules:**
- **Past-tense or noun phrases that name an event.** ✅ `saved(Entry)`, `deleted`, `subscribed`, `themeChanged`. ❌ `closeAndRefreshList`, `tellParentToOpenPaywall`.
- **Speak the child's vocabulary, not the parent's.** The child does not know which parent presents it; multiple parents may. `PaywallFeature.Delegate.subscribed` works for `ThemePickerFeature` and for `SettingsFeature` alike.
- **Carry just enough payload to be useful.** Pass the saved entity if downstream consumers will use it; pass nothing if a re-fetch is cheaper than a stale snapshot.
- **`Delegate: Equatable`**, never `Sendable`-only. Equatability lets `TestStore.receive(\.delegate.saved)` work cleanly.

**Side rule — the `@Presents` dismiss-after-delegate dance.** When the parent reacts to a delegate, it usually also needs to dismiss the child. Do this explicitly and synchronously by setting the optional to `nil`:

```swift
case .paywall(.presented(.delegate(.subscribed))):
    state.paywall = nil          // ← dismiss
    state.themePicker = .init()  // ← present next
    return .merge(...)
```

Don't rely on the child to dismiss itself by sending `.delegate(.dismissed)` and hoping the parent gets there. For navigation-stack flows (e.g. a pushed sheet emits `.delegate(.deleted)`), the parent both pops and applies the change in one place — see §7.

---

## 6. Bindings: `BindableAction` + `BindingReducer`, not manual `Binding(get:set:)`

> When a SwiftUI view drives state — text fields, toggles, date pickers, sheets dismissed by setting an item to `nil`, alerts driven by a `String?` error message — wire it through TCA's binding pipeline. **Never** construct `Binding(get:set:)` by hand inside the view. The manual form bypasses the reducer's binding pipeline, makes tests asymmetric, and silently breaks under `@ObservableState`.

### 6.1 The pattern

Three pieces work together:

1. **`Action: BindableAction`** with `case binding(BindingAction<State>)` at the top of the enum.
2. **`BindingReducer()` at the start of `body`** — applies all binding writes to state automatically.
3. **`@Bindable var store` in the view** — projects each `State` property into a `Binding<T>` via `$store.<property>`.

```swift
@Reducer
struct WaterLogFeature {

    @ObservableState
    struct State: Hashable {
        var draftAmountML: Int
        var notes: String
        var isReminderOn: Bool
        var pickedDate: Date
        // Optional fields drive sheet/alert presentation:
        var errorMessage: String?
        var selectedEntry: HydrationEntry?
    }

    enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case save
        // ...
    }

    var body: some ReducerOf<Self> {
        BindingReducer()              // ← required for binding writes to mutate state

        Reduce { state, action in
            switch action {
            case .binding:
                return .none           // ← binding mutations already applied; usually no-op

            case .save:
                // ...
            }
        }
    }
}

struct WaterLogView: View {

    @Bindable var store: StoreOf<WaterLogFeature>

    var body: some View {
        Form {
            TextField("Notes", text: $store.notes)
            Toggle("Reminder", isOn: $store.isReminderOn)
            DatePicker("When", selection: $store.pickedDate)
        }
    }
}
```

Setting `$store.notes = "x"` from SwiftUI fires `.binding(.set(\.notes, "x"))`. `BindingReducer()` applies it to `state.notes`. No round-trip `case notesChanged(String)` action needed.

### 6.2 Optional state for sheets — pass `$store.<optional>` to `.sheet(item:)`

`@ObservableState var item: T?` plus `@Bindable var store` makes the optional binding presentation-ready. **Do not** wrap it in a manual `Binding(get:set:)` to convert to a Bool.

```swift
.sheet(item: $store.selectedSpecies) { species in
    SpeciesDetailScreen(species: species)
}
```

When the user dismisses the sheet, SwiftUI sets the binding to `nil` → fires `.binding(.set(\.selectedSpecies, nil))` → `BindingReducer()` applies → `state.selectedSpecies = nil`. No `.dismissed` action, no manual closure plumbing.

### 6.3 Alerts — embed the `ErrorAlert` reducer from `SharedUI`

For modal alerts (anything driven by a failure path), do **not** model the error as `var errorMessage: String?` and bridge it to `Binding<Bool>` via a hand-rolled `isPresent()` extension. That pattern relocates the manual `Binding(get:set:)` instead of removing it, and it doesn't compose.

Instead, embed the reusable [`ErrorAlert`](../Sources/SharedUI/ErrorAlert.swift) reducer from `SharedUI`. It owns its own `@Presents var alert: AlertState<...>?` and exposes a single `.show(title:message:)` action — failure paths just send to it.

**State + Action wiring:**

```swift
import SharedUI

@Reducer
struct WaterLogFeature {

    @ObservableState
    struct State: Hashable {
        // ... feature fields ...
        var errorAlert = ErrorAlert.State()
    }

    enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case save
        case saveComplete(Result<HydrationEntry, Error>)
        case errorAlert(ErrorAlert.Action)
        case delegate(Delegate)
    }

    var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {
            case .saveComplete(.failure(let error)):
                state.isLoading = false
                return .send(.errorAlert(.show(
                    title: String(localized: "WaterLog.Error.Title", bundle: .module),
                    message: error.localizedDescription
                )))

            case .errorAlert:
                return .none

            // ...
            }
        }
    }
}
```

**View wiring** — single line, no manual binding:

```swift
.alert($store.scope(state: \.errorAlert.alert, action: \.errorAlert.alert))
```

`ErrorAlert` itself owns the OK button copy (localized in `SharedUI`'s `Localizable.xcstrings` as `Common.Alert.OK`), the `@Presents` plumbing, and the `.alert(.dismiss)` / `.alert(.presented(.ok))` paths that nil-out the alert state. Features just send `.errorAlert(.show(...))` and forget.

**Confirmation- and delete-style alerts** follow the same pattern — when those primitives ship in `SharedUI` (mirroring [PhotoCRM's `ConfirmationAlert` / `DeleteAlert`](../../RJTech.iOS.PhotoCRM/App/Sources/Common/Alert/)), embed them the same way. Don't roll one-off `Binding(get:set:)` per feature.

### 6.4 Observing specific bindings in the reducer

When the reducer needs to react to a specific binding write — for example, validating a text field as the user types — pattern-match the keypath:

```swift
Reduce { state, action in
    switch action {
    case .binding(\.title):
        // user mutated `title` — re-validate
        if state.title.nonEmptyOrWhitespace != nil {
            state.isTitleValid = true
        }
        return .none

    case .binding:
        return .none

    case .save:
        // ...
    }
}
```

`case .binding(\.title)` matches only when the binding action targets the `title` keypath. Other binding writes fall through to the catch-all `case .binding`. This keeps validation logic in the reducer rather than scattered across the view.

### 6.5 Anti-patterns

- ❌ **Manual `Binding(get: { store.foo }, set: { ... store.send(.fooChanged($0)) })`.** Use `$store.foo` plus `BindingReducer()`. The manual form bypasses the binding pipeline, makes tests asymmetric, and breaks under `@ObservableState`.
- ❌ **Custom `case fooDismissed` action whose only job is `state.foo = nil`.** Drop the action; `BindingReducer()` already handles nil-out via `.binding(.set(\.foo, nil))`. The custom action is redundant noise.
- ❌ **Hand-rolled `Binding<Wrapped?>.isPresent()` extension** to bridge optional state to a Bool binding for `.alert(isPresented:)`. Use the [`ErrorAlert`](../Sources/SharedUI/ErrorAlert.swift) reducer from `SharedUI` (§6.3) — it owns the binding plumbing once, in one place, and composes via `Scope` + `.alert($store.scope(...))`. The extension just relocates the manual `Binding(get:set:)` rather than removing it.
- ❌ **Forgetting `BindingReducer()` in `body`.** Without it, binding writes never reach state — bindings appear "frozen" at runtime. `BindingReducer()` must be the first reducer in the body composition so binding mutations apply before custom logic runs.
- ❌ **Using `@Bindable` without `BindableAction` on the action enum.** The `$store.foo` projection is unavailable; the compiler will error. Conform `Action` to `BindableAction` and add `case binding(BindingAction<State>)`.

### 6.6 Testing bindings and embedded alerts

Test binding mutations exhaustively, same as any other action — using `.binding(.set(\.<keypath>, value))`:

```swift
await store.send(.binding(.set(\.title, "Hello"))) {
    $0.title = "Hello"
    $0.isTitleValid = true        // include any side effects of `.binding(\.title)` keypath observers
}

// Sheet dismissal driven by setting `selectedSpecies` to nil:
await store.send(.binding(.set(\.selectedSpecies, nil))) {
    $0.selectedSpecies = nil
}
```

Don't introduce a `.dismissed` action just to make the test "look clean." The binding-set form is the canonical assertion and matches what SwiftUI actually fires at runtime.

**For embedded `ErrorAlert`**, assert both the `.show` action and the resulting `AlertState`:

```swift
await store.receive(\.saveComplete.failure) {
    $0.isLoading = false
}
await store.receive(\.errorAlert.show) {
    $0.errorAlert.alert = AlertState {
        TextState(WaterLogFeature.errorTitle)
    } actions: {
        ButtonState(role: .cancel, action: .ok) {
            TextState(ErrorAlert.okTitle)
        }
    } message: {
        TextState(error.localizedDescription)
    }
}

// OK on the alert dismisses it:
await store.send(.errorAlert(.alert(.presented(.ok)))) {
    $0.errorAlert.alert = nil
}
```

`ErrorAlert.okTitle` is `public` on the reducer — tests reach it without `@testable import`. Use `expectedErrorAlert(title:message:)` from the **`AppTesting`** package target (see §16) to construct the matching `AlertState` — don't redefine it per-feature.

### 6.7 Buttons: use `Button(role:)` for system-semantic actions

> When a button has a system-recognized role (close, cancel, destructive), use the role-based `Button` initializer. The system supplies the glyph, the styling, and a localized accessibility label automatically. **Never** hand-roll an `Image(systemName: "xmark")` button + `.accessibilityLabel(...)` for a close action that SwiftUI already knows how to render.

The pattern:

```swift
.toolbar {
    ToolbarItem(placement: .cancellationAction) {
        Button(role: .close) {
            store.send(.closeTapped)
        }
    }
}
```

That's the entire close-button. SwiftUI renders the X glyph at the platform-correct size (subtly different on iPhone vs iPad), supplies the localized "Close" accessibility label across every system locale, and applies the cancel-style toolbar treatment.

**The roles to know:**

| Role | When to use | What SwiftUI renders |
|---|---|---|
| `.close` | **Sheet root only.** Fires `closeTapped → delegate(.dismissed)` in the reducer. Pushed screens never need this — see the rule below. | X glyph + system "Close" accessibility label |
| `.cancel` | Explicit "Cancel" button in a confirmation dialog or alert. | "Cancel" text label, secondary styling |
| `.destructive` | Buttons whose action removes data. Pixfin has none in v1 (see [feedback_no_destructive_actions](feedback_no_destructive_actions.md)) — listed for completeness. | Red text, destructive prominence |

**Drop the manual `.accessibilityLabel(...)` override and its xcstrings key.** The role's system label is already localized; piling a custom `<Feature>.CTA.Close` key on top is redundant work and an extra string to maintain. Use a custom label only when the button's role differs from its visible meaning (rare).

**Pushed screens never get a close button.** When a feature is presented by being pushed onto a parent's `NavigationStack` (via `Path` element or `.navigationDestination(item:)`), `NavigationStack` already supplies a system back chevron in the leading toolbar position — that *is* the dismissal affordance. Adding `Button(role: .close)` to a pushed screen creates two competing exits in the same toolbar (the system chevron + the X), which looks broken. If a screen is presented in **both** sheet and push contexts, design the screen *without* the close button and let the sheet caller wrap it: `.sheet(item:) { childStore in NavigationStack { FeatureView(store: childStore) } }` so the sheet root inherits the same back-chevron-only affordance. Single source of truth for dismissal at the screen's root step.

This also means a feature presented exclusively via push doesn't need a `closeTapped` action or a `.delegate(.dismissed)` case at all — system back clears the binding (`@Presents` optional → nil, or `StackState` element popped), which TCA's `.ifLet` / `.forEach` cleans up automatically with no reducer round-trip. Don't keep `closeTapped` as dead code "for future use"; remove it and re-add when a real close button comes back.

**When NOT to use `Button(role:)`:**

- Pushed screens (per the rule above) — system back chevron is the close affordance.
- Primary CTAs (e.g., "Subscribe", "Continue", "Start tank") — these are app-specific, not system-semantic. Use the standard `Button { ... } label: { Text("Feature.CTA.Continue", bundle: .module) }` form.
- Buttons with custom artwork (sprites, gradient backgrounds) — `Button { ... } label: { ... }` so you control the label.
- Toolbar items that hand-pick a system symbol (e.g. `share`, `info.circle`) — those don't have a `ButtonRole`, so use the standard form.

**Testing.** Role-based buttons fire the same action as any other button — there's nothing role-specific to assert in `TestStore` tests. Reducer tests assert `closeTapped → delegate(.dismissed)` exactly as before. Snapshot tests pick up the new glyph automatically; refresh reference images on first run after switching to `Button(role:)`.

**Migration heuristic.** Anywhere code reads:

```swift
Button {
    store.send(.closeTapped)
} label: {
    Image(systemName: "xmark")
        .font(.body.weight(.semibold))
}
.accessibilityLabel(Text("<Feature>.CTA.Close", bundle: .module))
```

…replace with `Button(role: .close) { store.send(.closeTapped) }` and delete the `<Feature>.CTA.Close` xcstrings entry.

### 6.8 Reduce Motion

> **Any feature with motion or animation must honor `accessibilityReduceMotion`.** Observe it once in the view, thread it through `State`, and gate motion in the render layer from state — never read `UIAccessibility` / `UITraitCollection` / the environment from inside a reducer or an SKScene.

The flow mirrors every other external input — one-way and testable:

```swift
// View: observe the environment, forward it into the reducer.
@Environment(\.accessibilityReduceMotion) private var reduceMotion
// ...
.onChange(of: reduceMotion, initial: true) { _, new in
    store.send(.reduceMotionChanged(new))
}
```

```swift
// Feature: store it on State; push it into children via reduce(...),
// the same as any other input — children never read the environment.
case let .reduceMotionChanged(value):
    state.reduceMotion = value
    return .none
```

The render layer (SpriteKit scene, SwiftUI animation) reads `state.reduceMotion` and gates motion from it. The reference path is `TankView` → `TankFeature` → `CreatureSimulationFeature` → `TankScene`: the view observes the trait, the parent pushes it into the simulation child via `reduce(...)`, and the scene reads `state.reduceMotion` to suppress the step-driven parallax while the reducer-owned targets stay deterministic.

**What to suppress vs. keep.** Reduce Motion targets *vection* — motion that simulates self-movement or can trigger vestibular discomfort, not animation in general:

- **Suppress:** large translational moves, full-field or coherent-direction parallax / optical flow, big scale / slide / spring transitions — anything that reads as "the world is moving past you."
- **Keep:** small, incoherent, ambient motion (subtle fades, gentle independent particles, a slow idle wiggle). The test is "could this read as self-motion," not "does this move at all."

**Always preserve an equivalent non-motion representation of the same information.** If a motion conveys state or progress, suppressing it under Reduce Motion must not leave those users with *less information* — the same signal has to remain through a non-motion channel (a color / gradient / opacity shift, a bar, a label, a count). Example: the journey-progress cue is a coherent particle flow (suppressed under RM), but the keyframe-driven backdrop hue/gradient still advances with progress and the steps bar is unchanged, so RM users still perceive progress — just without the optical flow.

**Testing.** Because `reduceMotion` lives on `State`, reducer tests assert the RM path deterministically (e.g. derived motion targets are identical / clamped when `reduceMotion: true`) — do this for any feature whose state derives motion. When the motion is purely render-side (an SKScene transform with no reducer-observable effect) there is no unit/snapshot surface: say so explicitly in the change and verify manually with Reduce Motion toggled both ways (Settings → Accessibility → Motion → Reduce Motion, or Xcode's Environment Overrides).

**Anti-patterns:**

- ❌ Reading `UIAccessibility.isReduceMotionEnabled` / `traitCollection` inside a reducer or SKScene. Thread it through `State` so it stays one-way and testable.
- ❌ Suppressing a motion cue under Reduce Motion and leaving nothing in its place — that's an information regression, not an accessibility win.
- ❌ Treating Reduce Motion as "disable all animation." Gentle ambient / idle motion is fine; only vection-inducing motion is in scope.

### 6.9 VoiceOver / accessibility

> **Every screen must read correctly under VoiceOver.** VoiceOver behaviour is determined almost entirely by the view code, so it's a per-feature authoring concern — like Reduce Motion (§6.8). The product baseline is in [FEATURES.md](FEATURES.md) §3.11; this is the *how*.

**The rules (every feature):**

- **Hide decorative imagery.** A purely visual `Image(systemName:)` or piece of artwork carries nothing VoiceOver should read — mark it `.accessibilityHidden(true)`. (The animated SpriteKit scene is opaque to VoiceOver anyway; surface its *state* through the SwiftUI controls overlaying it, not the scene.)
- **Every actionable control stays labeled — including transient states.** A native `Button` / `Toggle` with a `Text` label announces itself correctly. **Watch dynamic labels:** a button that swaps its label for a spinner while loading (`if isLoading { ProgressView() } else { Text(…) }`) goes *nameless* in that state — pin a stable name with `.accessibilityLabel(Text("…", bundle: .module))` on the **Button** (outside the label closure) so it stays announced through every state. The `.disabled` trait already conveys "busy."
- **Selectable cells convey selection as a *trait*, not a glyph.** A picker row (theme / journey / species) marks the selected item with a visual indicator (filled circle, checkmark) — that glyph is decorative, so hide it (`.accessibilityHidden(true)`) and announce the state on the row's control with `.accessibilityAddTraits(isSelected ? .isSelected : [])`. VoiceOver then says "…, selected" instead of reading the indicator aloud as "circle." (Same for a lock glyph on a premium-gated row — hide the icon; the row's *text* carries the "Premium" meaning.)
- **Screen titles are headers.** Add `.accessibilityAddTraits(.isHeader)` to each screen's title `Text` so VoiceOver users can jump to it via the heading rotor and perceive structure.
- **Move focus when content swaps in place.** When navigation changes the screen *without* a push/pop (a paged `TabView`, an in-place step flow), VoiceOver focus is left behind on the old position. Drive it with `@AccessibilityFocusState` on the container, thread the projected binding into each screen, bind each title with `.accessibilityFocused(_:equals:)`, and move it on the state change:

```swift
@AccessibilityFocusState private var focusedStep: Step?

TabView(selection: $store.step) {
    // each screen's title: .accessibilityFocused($focusedStep, equals: <that step>)
}
.onChange(of: store.step) { _, newStep in focusedStep = newStep }   // announce the new screen
```

- **Reading order follows layout** (top-to-bottom, leading-to-trailing) — keep title before subtitle. Only reach for `.accessibilityElement(children: .combine)` when two texts genuinely read as one phrase; usually leave them separate so users can skip.

**Testing.** Accessibility modifiers are **view-only** — they render nothing, so snapshot baselines and reducer behaviour are unchanged and they need **no Swift test** (flag it explicitly, as with §13.5 identifiers). They're also invisible to the XCUITest suite, which runs with VoiceOver **off**. So VoiceOver is verified manually: the **Accessibility Inspector** (Xcode → Open Developer Tool) audits labels / traits / contrast / hit-targets against the booted sim, and **focus movement needs VoiceOver actually on** (no headless tool drives VoiceOver focus). Call it out as a manual-verify in the change, the same way render-side Reduce Motion is (§6.8).

---

## 7. The `*NavigationStackFeature` pattern

### 7.1 Sheets for one-shots, push for linear multi-step flows

> **Multi-step *linear* flows belong on a `NavigationStack`, not stacked sheets.** A sequential progression where each step advances toward a single end goal (theme → species → naming → confirm; list → detail → edit) wants the system back chevron at every level, slide transitions, and a stable "I'm N steps deep" mental model. Don't fake that with modals on top of modals — push the whole flow onto a parent stack.

**Sheets compose fine when each layer is a leaf.** Sheet-from-sheet is *not* universally banned — it's the natural shape when the inner sheet is a one-shot configuration / secondary screen related to the outer sheet, not a step in a linear progression. Example: `WaterLogFeature` (manage today's logs) presents `WaterRemindersFeature` (set reminder times) as a second sheet. Both are self-contained, both dismiss with swipe-down, the relationship is "configure an aspect of the parent" rather than "step N of N." iOS handles this correctly and Apple's own apps do it routinely.

**Use push when:**

- The flow has clear sequential steps the user advances through (theme → species → naming → confirm).
- Each step needs its own back-button-to-previous-step navigation.
- The list-detail pattern applies (the `*NavigationStackFeature` triple in §7.2).
- A reused feature needs to land in a stack from one parent and a sheet from another — design it push-only and let the sheet caller wrap: `.sheet(item:) { NavigationStack { FeatureView(store:) } }`.

**Use a sheet (or sheet-from-sheet) when:**

- The presented screen is a leaf — a one-shot the user finishes and dismisses.
- The relationship is "configure / look at / do this thing once," not "step N of N."
- The screen is unrelated to the surrounding flow (a paywall presented over any context, an onboarding replay).

**Don't:**

- Stack sheets to fake a linear flow. If you find yourself presenting sheet → sheet → sheet for theme → species → naming, that's the anti-pattern this section exists to prevent — push the flow instead.
- Present a *push that escapes the sheet's `NavigationStack`*. Inner pushes inside a sheet's own `NavigationStack` are the right tool; pushes that punch out to a parent stack from inside a sheet are confusing for both the framework and the user.
- **Show two back buttons in the toolbar.** When a multi-step flow lives inside a *single* pushed destination with internal step state (the way `ThemePickerFeature` switches between theme / species / naming inside one Path element), the parent `NavigationStack` is still drawing its system back chevron — and any custom step-back button you add in `.navigation` placement renders *next to* it, not in place of it. The user sees two `<` glyphs side by side: the system one pops the whole flow, yours steps inward by one substep. Fix it by hiding the system chevron at non-root substeps so only the inner step-back is visible:

  ```swift
  .navigationBarBackButtonHidden(store.step != .root)   // .theme in our case
  .toolbar {
      if store.step != .root {
          ToolbarItem(placement: .navigation) {
              Button { store.send(.backTapped) } label: {
                  Image(systemName: "chevron.left")
              }
          }
      }
  }
  ```

  At the root substep the system back chevron pops the entire pushed destination off the parent stack (the user's "abandon the flow" affordance). At deeper substeps the custom button steps the inner state back by one. Same back-glyph affordance, never two of them.

**Delegate consequence:**

- **Sheet-presented features** emit `.dismissed` (close button → `.delegate(.dismissed)` → parent clears the optional).
- **Push-presented features** don't emit `.dismissed` — system back chevron clears the binding (`@Presents` optional → nil, or `StackState` element popped) directly via `.ifLet` / `.forEach`. No `closeTapped` action, no `.dismissed` delegate case (per §6.7).

### 7.2 List-detail flow: the `*NavigationStackFeature` triple

A list-detail flow always lives in three features:
- `<Name>ListFeature` — the root screen of the stack (e.g. `GalleryListFeature`)
- `<Name>Feature` — a detail or editor screen pushed onto the stack (e.g. `GalleryEntryFeature`)
- `<Name>ListNavigationStackFeature` — owns the `StackState` + `Path` enum, scopes to the root feature, and is the **only** place that intercepts delegate actions from pushed children

```swift
@Reducer
struct GalleryListNavigationStackFeature {

    @Reducer
    enum Path {
        case entryDetails(GalleryEntryFeature)
        case filteredEntries(FilteredEntriesFeature)
        case themePicker(ThemePickerFeature)
    }

    @ObservableState
    struct State: Hashable {
        var path = StackState<Path.State>()
        var gallery = GalleryListFeature.State()
    }

    enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case gallery(GalleryListFeature.Action)
    }

    var body: some ReducerOf<Self> {
        Scope(state: \.gallery, action: \.gallery, child: GalleryListFeature.init)
        Reduce { state, action in
            switch action {

            // Theme picker pushed deep in the stack selected → pop, push value into previous screen
            case .path(.element(let id, action: .themePicker(.delegate(.selected(let theme))))):
                state.path.pop(from: id)
                guard let lastId = state.path.ids.last else { return .none }
                state.path[id: lastId, case: \.entryDetails]?.reduce(theme: theme)
                return .none

            case .path(.element(let id, action: .themePicker(.delegate(.cleared)))):
                state.path.pop(from: id)
                guard let lastId = state.path.ids.last else { return .none }
                state.path[id: lastId, case: \.entryDetails]?.reduce(theme: nil)
                return .none

            // Detail screen deleted → pop + refresh root list
            case .path(.element(let id, action: .entryDetails(.delegate(.deleted)))):
                state.path.pop(from: id)
                return state.gallery.fetch().map(Action.gallery)

            // Detail screen edited a stat → refresh root list (no pop)
            case .path(.element(_, action: .entryDetails(.delegate(.statsUpdated)))):
                return state.gallery.fetch().map(Action.gallery)

            default:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
    }
}

extension GalleryListNavigationStackFeature.Path.State: Hashable {}
```

**Five rules for navigation-stack features:**

1. **`Path` is a `@Reducer enum`.** Each case is `case <name>(<Feature>)`. The compiler synthesises `Path.State` and `Path.Action`.
2. **State holds `var path = StackState<Path.State>()` plus the root feature's state.** Both are unmarked (`internal`) — the SwiftUI `NavigationStack(path:)` binding needs them, as does the navigation reducer that intercepts delegate edges.
3. **Three kinds of delegate handlers, in order:**
   - **Pop + apply value:** child saved/deleted, parent pops it and pushes the value into the previous screen via that screen's `mutating reduce(...)`.
   - **Pop + refresh root:** terminal action (e.g. `deleted`) that invalidates the list — pop and call `state.sessions.fetch()`.
   - **No-pop + refresh root:** child stayed visible but root's data changed (e.g. `paidUpdated` from inside detail) — just call `fetch()`.
4. **Do not put business logic in the navigation feature.** Its only job is wiring delegate edges. If the body grows beyond ~50 lines of switch cases, you're solving the wrong problem in the wrong place.
5. **The NavigationView wrapper is a sibling struct in the same file**, not buried elsewhere:

```swift
struct GalleryListNavigationStack: View {

    @Bindable var store: StoreOf<GalleryListNavigationStackFeature>

    var body: some View {
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            GalleryListView(store: store.scope(state: \.gallery, action: \.gallery))
        } destination: { store in
            switch store.case {
            case .entryDetails(let store): GalleryEntryView(store: store)
            case .filteredEntries(let store): FilteredEntriesView(store: store)
            case .themePicker(let store): ThemePickerView(store: store)
            }
        }
    }
}
```

**Cross-tab coordination** lives one level up, in `AppFeature`. For example: when a tank is completed inside the Home tab and that completion needs to invalidate the Gallery tab's stats:

```swift
// In AppFeature.body
case .tank(.path(.element(_, action: .tankDetails(.delegate(.completed))))):
    state.gallery.path = .init()
    return state.gallery.gallery.fetch().map { .gallery(.gallery($0)) }
```

`AppFeature` reaches into its child navigation features the same way: clear the path, then call the root feature's `fetch()` mutating-reduce-style helper.

### 7.3 Linear multi-step flows: one feature per step

> **Each substep of a linear push flow is its own feature, pushed as its own `Path` element. Don't build a single feature with internal `step:` state and try to swap content per substep.**

The new-tank flow on the Home tab is the canonical example — three pushed destinations, not one:

```swift
@Reducer
public enum Path {
    case themePicker(ThemePickerFeature)        // step 1: pick theme
    case speciesPicker(SpeciesPickerFeature)    // step 2: pick species (init takes theme)
    case creatureNaming(CreatureNamingFeature)  // step 3: name creature (init takes theme + species)
}
```

**Why per-step features, not a single feature with `step` state:**

- `NavigationStack` provides the system back chevron at the boundary between path elements, not between substeps inside a single destination. A single destination with internal `step` state has *one* system back chevron per push — popping the whole destination — for every substep. To navigate intra-step you'd add a custom `chevron.left` toolbar item, which renders *next to* the system one and produces the "two back buttons" anti-pattern from §7.1.
- Per-step features mean per-step pushes. System back at species pops to theme; at naming pops to species; at theme pops the entire flow off the parent stack. No custom back UI required, no `.navigationBarBackButtonHidden`, no `backTapped` action.
- State stays focused. ThemePicker has `selectedTheme` only. SpeciesPicker has `theme: SpeciesTheme` (let, passed in) plus its own `availableSpecies` / `selectedSpecies`. CreatureNaming has `theme` + `species` (both `let`) + `creatureName`. Nothing leaks between steps; no `if step == .X` branches anywhere.

**State threading — encode the precondition in the type.** Each downstream step's `init` takes the upstream selections as `let` parameters. The species picker can't exist without a theme; the naming step can't exist without a theme + species:

```swift
public struct State: Hashable {
    public let theme: SpeciesTheme
    public let species: Species
    var creatureName: String
    public init(theme: SpeciesTheme, species: Species) { ... }
}
```

No optionals to guard against, no "what if the theme isn't set" code paths.

**Delegate threading — carry the upstream context forward** so the navigation feature doesn't walk the path back to find values from earlier steps:

```swift
// SpeciesPickerFeature.Delegate
case speciesSelected(theme: SpeciesTheme, species: Species)
```

The navigation reducer reads the delegate and pushes the next step with both values in hand:

```swift
case let .path(.element(_, action: .speciesPicker(.delegate(.speciesSelected(theme, species))))):
    state.path.append(.creatureNaming(CreatureNamingFeature.State(theme: theme, species: species)))
    return .none
```

**Terminal step → collapse the entire flow.** The last step's confirm delegate carries a fully-formed result tuple. The navigation feature clears the whole path and forwards the result to the root feature via a public effect-returning helper:

```swift
case let .path(.element(_, action: .creatureNaming(.delegate(.confirmed(theme, species, name))))):
    state.path = StackState()                                          // collapse the entire flow
    return state.tank
        .confirmNewTank(theme: theme, species: species, name: name)    // → Effect<TankFeature.Action>
        .map(Action.tank)
```

(`state.path = StackState()` is the canonical "pop everything"; `state.path.removeAll()` works equivalently. Either collapses N elements at once — don't iterate `pop(from:)` per element.)

**Branch handlers (locked theme tap, etc.) pop just the triggering element.** When a step's delegate signals an exit branch — paywall prompt, abandon-and-return — pop that one element and call a `mutating` helper on the root feature:

```swift
case .path(.element(let id, action: .themePicker(.delegate(.subscribePromptTapped)))):
    state.path.pop(from: id)
    state.tank.presentPaywall()
    return .none
```

**Re-popping a step destroys its state.** When the user backs from species → theme and re-pushes species, a *new* `SpeciesPickerFeature.State(theme:)` is constructed and the previous selection is gone. That's intentional: species selection only makes sense relative to the chosen theme, so a theme change should reset the species pick. If you find yourself wanting to preserve cross-pop state, the flow probably wants different shape.

---

## 8. The `RootFeature` pattern (gating, not tabs)

Above `AppFeature` sits a `RootFeature` whose only job is to decide which screen the app is showing right now — `onboarding` or `app`. There is no login screen because Pixfin has no auth (per FEATURES.md §8).

State is a **struct holding a `@Shared` gate flag plus a `screen: Screen` case-pathable enum**. The flag (`hasSeenOnboarding`) lives in `State` rather than at the reducer level so the persistence-derived value stays in the place TCA's tools (`TestStore`, observation, snapshots) already track. The screen enum holds the live child state for whichever flow is mounted.

```swift
@Reducer
public struct RootFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {

        @Shared(.appStorage("hasSeenOnboarding")) public var hasSeenOnboarding: Bool = false
        public var screen: Screen

        @CasePathable
        public enum Screen: Hashable {
            case onboarding(OnboardingFeature.State)
            case app(AppFeature.State)
        }

        public init() {
            self.screen = hasSeenOnboarding ? .app(.init()) : .onboarding(.init())
        }
    }

    public enum Action {
        case onboarding(OnboardingFeature.Action)
        case app(AppFeature.Action)
    }

    public var body: some Reducer<State, Action> {
        Reduce { state, action in
            switch action {
            case .onboarding(.delegate(.completed)):
                state.$hasSeenOnboarding.withLock { $0 = true }
                state.screen = .app(.init())
                return .none

            default:
                return .none
            }
        }
        .ifCaseLet(\.screen.onboarding, action: \.onboarding) {
            OnboardingFeature()
        }
        .ifCaseLet(\.screen.app, action: \.app) {
            AppFeature()
        }
    }
}
```

**Why struct-with-screen-enum, not state-as-enum directly:**

- **`@Shared` slices live in state.** The persistence flag belongs in `State` alongside any other persisted-yet-observed value (per STACK.md §2.3). A state-as-enum can't carry a `@Shared` property without per-case duplication; struct-with-screen-enum carries the flag once.
- **No `loading` case needed.** `@Shared(.appStorage(...))` reads synchronously from `UserDefaults`, so `State.init()` can compute the initial screen on the spot. No `.checkOnboarding` bootstrap action, no flicker, no first-frame loading view.
- **Restoration is deterministic.** The flag's value at `State.init()` time picks the screen. A `TestStore` constructed from `State()` gets the same routing the live app would for that flag value.

**Mechanics worth pinning:**

- **`Screen` is `@CasePathable`** — gives `.ifCaseLet(\.screen.<case>, ...)` and `store.scope(state: \.screen.<case>, ...)` chained through the struct's `screen` property.
- **`@Shared` mutation goes through `state.$flag.withLock { ... }`** — same `withLock` discipline as a reducer-level `@Shared`, just prefixed with `state.` because the projected value is on `State`, not the reducer.
- **`State.init()` reads `hasSeenOnboarding` directly** — Swift initializes the property wrapper from the declaration's default (`= false`) before `init()` runs, so the wrapped value is readable. No need for an explicit `_hasSeenOnboarding = Shared(...)` unless a parent needs to inject the `Shared` (not needed for this app).

`RootFeature` decides `onboarding (if !hasSeenOnboarding) → app`. Onboarding completion flips the flag and swaps the screen in one reducer step. `AppFeature` owns the 3-tab `TabView` (or `NavigationSplitView` on iPad) per FEATURES.md §3.0.

> `hasSeenOnboarding` is `.appStorage` (default `false`) in **both** configurations: onboarding shows once on a clean install, then is skipped on every later launch. There is no DEBUG skip-onboarding shortcut — see §8.1 for the dev-state persistence convention.

### 8.1 Dev-state convention: local in DEBUG, CloudKit in RELEASE

**Every persisted `@Shared` slice is `#if DEBUG → local` / `#else → CloudKit-mirrored (or local)`.** Both branches *persist* — a dev build survives relaunch — but DEBUG stays purely on-device while RELEASE adds a CloudKit mirror to the irreplaceable slices. This covers the `SharedKeys.swift` keys (`currentTank`, `hydrationLog`, `galleryRecords`, `daysActive`, `currentLifetimeSteps`, `lifetimeTanksStarted`, `soundEnabled`, `iapEntitlements`) and `RootFeature`'s inline `hasSeenOnboarding`.

The key-type constraint differs between strategies (`FileStorageKey` / `CloudKitMirroredFileStorageKey` / `AppStorageKey`), so the branch is compile-time:

```swift
#if DEBUG
extension SharedReaderKey where Self == FileStorageKey<Tank?>.Default {
    /// DEBUG — local App Group file (`.dev` container); never the network.
    public static var currentTank: Self {
        Self[.fileStorage(AppGroup.containerURL.appending(path: "currentTank.json")), default: nil]
    }
}
#else
extension SharedReaderKey where Self == CloudKitMirroredFileStorageKey<Tank?>.Default {
    /// RELEASE — local file PLUS a mirror to the user's private CloudKit DB.
    public static var currentTank: Self {
        Self[
            .cloudKitMirroredFileStorage(
                AppGroup.containerURL.appending(path: "currentTank.json"),
                recordName: "currentTank"
            ),
            default: nil
        ]
    }
}
#endif
```

**DEBUG persists, on-device only.** Dev builds survive relaunch (file / appStorage in the `.dev` App Group container) but never round-trip through a real iCloud account: `cloudSyncService`'s DEBUG `liveValue` is a `Noop`, and the launch restore (`CloudSyncFeature`) short-circuits at the account check. RELEASE is the only configuration that touches CloudKit (STACK.md §5.2).

**The one exception — `galleryRecords` is `.inMemory` in DEBUG, seeded at launch.** It resets each launch and `AppLaunch.bootstrap()` seeds it with the 14-creature dev roster (`MockGalleryRepository.seed`), so the gallery always opens onto a full set of sprites; completed tanks show in-session but don't survive relaunch. (RELEASE `galleryRecords` is CloudKit-mirrored like the others.)

**Invariant — strategy swap only.** Key identifiers and persisted data shapes are identical across branches (STACK.md §5.2.3), so reducers, views, call sites, and tests are untouched. `@Shared(.currentTank)` resolves to whichever `SharedReaderKey` extension the active build configuration compiled.

**Onboarding shows once.** `hasSeenOnboarding` is `.appStorage` (default `false`) in both configs — onboarding appears on a clean install, then is skipped on every later launch. There is no DEBUG inMemory-skip; `RootFeature.State.init()` reads the persisted flag the same way in both configurations.

**`lifetimeTanksStarted` is file-backed** (DEBUG `.fileStorage`, RELEASE `.cloudKitMirroredFileStorage`), not appStorage, so it reuses the same custom key as the other mirrored slices and its difficulty-ramp ordinal survives reinstall.

---

## 9. The `EntryPoint.swift` boundary

Each Apple-required Xcode target holds exactly one file with the `@main` attribute and nothing else. There are four: `App/EntryPoint.swift` (iOS app) and `Widget/EntryPoint.swift` (widget) keep that name; the two watch targets keep Xcode's template-generated names — `Watch/PixfinWatchApp.swift` (watch app) and `WatchWidget/PixfinWatchWidgetBundle.swift` (watch complication extension) — but follow the same thin-boundary rule: build the root store and mount a view from a package product, nothing more. The iOS app target's looks like:

```swift
import ComposableArchitecture
import Root
import SwiftUI

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: ...) -> Bool {
        AppLaunch.bootstrap()   // launch-time setup (crash reporting); the app target imports no SDKs
        return true
    }
}

@main
struct EntryPoint: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            RootView(store: .init(initialState: .init(), reducer: { RootFeature() }))
        }
    }
}
```

No `.preferredColorScheme(...)` — Pixfin honors system Appearance per STACK.md §3.4. The entry point owns the global store. SDK bootstrapping stays out of it: crash reporting (Sentry) is started from each app's entry point — `AppLaunch.bootstrap()` (iOS) and `WatchLaunch.bootstrap()` (watch), both forwarding to `CrashReporter` in package targets — and analytics (TelemetryDeck) initializes lazily inside the live `AnalyticsService` provider, so neither app target imports an SDK directly. Everything below it is declared in package targets. The watch app's `PixfinWatchApp.swift` is the same shape — its `init()` calls `WatchLaunch.bootstrap()`, then it mounts `WatchAppView` from the `WatchUI` product; the complication's `PixfinWatchWidgetBundle.swift` mounts the `Widget` from `WatchComplications`.

---

## 10. Dependencies — three layers, three names

Side effects are organised into three role-named layers. Each is a `@Dependency`-registered protocol. **Reducers never call `URLSession`, `HKHealthStore`, `Transaction.currentEntitlements`, etc. directly** — they always go through one of these.

| Layer | Suffix | Owns | Imports |
|---|---|---|---|
| **Repository** | `*Repository` | A single domain entity's CRUD: `entries(on:)`, `add(on:)`, `delete(id:)` | `Models` only |
| **Mapper** | `*Mapper` | Pure translation between layers: `Response → Domain`, `Domain → Request` | `Models` only |
| **Service** | `*Service` | Cross-cutting orchestration of platform APIs (StoreKit, HealthKit, CloudKit, notifications) | `Models`, plus the relevant Apple framework |

### 10.1 Repository

```swift
import Dependencies
import Foundation

// MARK: - Interface
protocol HydrationRepository: Sendable {
    func entries(on date: Date) async throws -> [HydrationEntry]
    func add(on date: Date) async throws -> HydrationEntry
    func delete(id: UUID) async throws
}

// MARK: - Implementation
final class HydrationRepositoryImpl: HydrationRepository, @unchecked Sendable {
    static let shared = HydrationRepositoryImpl()
    // ... in-memory or @Shared-backed storage
}

// MARK: - DependencyValues
extension DependencyValues {
    var hydrationRepository: any HydrationRepository {
        get { self[HydrationRepositoryKey.self] }
        set { self[HydrationRepositoryKey.self] = newValue }
    }
    enum HydrationRepositoryKey: DependencyKey {
        static let liveValue: any HydrationRepository = HydrationRepositoryImpl.shared
    }
}
```

**Conventions:**
- One file per repository: `HydrationRepository.swift` contains the protocol, the impl, and the `DependencyValues` extension. Mock data lives in a same-file `extension HydrationRepositoryImpl { static var mockEntries: [...] }`.
- The `liveValue` is a singleton `.shared`. Use `final class … @unchecked Sendable` while the backing store is an in-memory mock holding mutable state; flip to a `struct` once it is backed by `@Shared` / file storage / CloudKit.
- Methods take **plain Swift types** (`Date`, `Int`, `UUID`), never `Response`/`Request` types — those are mapper concerns.

### 10.2 Mapper

Translation between transport types and domain types is its own dependency, so reducers and repositories don't both depend on the shape of the wire format:

```swift
protocol ClientMapper: Sendable {
    func map(response: ClientResponse) -> Client
}

struct ClientMapperImpl: ClientMapper {
    static let shared = ClientMapperImpl()
    func map(response: ClientResponse) -> Client { ... }
}

extension DependencyValues {
    var clientMapper: any ClientMapper {
        get { self[ClientMapperKey.self] }
        set { self[ClientMapperKey.self] = newValue }
    }
    enum ClientMapperKey: DependencyKey {
        static let liveValue: any ClientMapper = ClientMapperImpl.shared
    }
}
```

**When to introduce a mapper:**
- Network/CloudKit responses where the wire shape diverges from the domain model
- A bundled JSON catalog (e.g. a sprite-atlas manifest) whose on-disk shape diverges from its in-app domain model
- Skip it for trivial 1:1 mappings — premature mapping is just boilerplate

### 10.3 Service

Services wrap platform APIs that don't fit a CRUD shape:

```swift
protocol SubscriptionService: Sendable {
    func currentEntitlement() async -> Entitlement
    func refreshEntitlements() async throws -> Entitlement
    func purchase(plan: SubscriptionPlan) async throws -> Entitlement
    func restorePurchases() async throws -> Entitlement
}

// Real impl
struct StoreKitSubscriptionService: SubscriptionService { ... }

// Mock impl (used as liveValue during development)
struct MockSubscriptionService: SubscriptionService {
    static let shared = MockSubscriptionService()
    // ...
}

extension DependencyValues {
    var subscriptionService: any SubscriptionService {
        get { self[SubscriptionServiceKey.self] }
        set { self[SubscriptionServiceKey.self] = newValue }
    }
    enum SubscriptionServiceKey: DependencyKey {
        static let liveValue: any SubscriptionService = MockSubscriptionService.shared
    }
}
```

**Pixfin services to expect** (per STACK.md §2.4):

| Service | Wraps |
|---|---|
| `HealthKitClient` | `HKHealthStore`, observer queries, background delivery |
| `NotificationsClient` | `UNUserNotificationCenter` |
| `StoreKitClient` / `SubscriptionService` | StoreKit 2 |
| `CloudSyncService` | CloudKit private DB |
| `HapticsClient` | `UINotificationFeedbackGenerator` |
| `AmbientAudioService` | `AVAudioEngine` + `AVAudioPlayerNode` — per-journey ambient loop (gapless, `.ambient` session) |
| `MailComposeService` | `MFMailComposeViewController` — presents the system mail composer for in-app feedback and returns a result (same "service drives a system sheet" shape as `SubscriptionService.purchase()`) |

(STACK.md §2.4 uses `*Client` for platform-API wrappers and this guide follows that — `*Service` and `*Client` are interchangeable in TCA literature, but pick one and apply consistently.)

**Analytics is a peer dependency in its own SPM target (`Sources/Analytics/`), not part of `AppDependencies`** — see §10.6 for wiring conventions and the `.analytics` reducer modifier.

### 10.4 Calling dependencies from a reducer

Inside the reducer, depend on the protocol and call it from `.run`:

```swift
@Dependency(\.hydrationRepository) var hydrationRepository
@Dependency(\.subscriptionService) var subscriptionService

case .save:
    state.isLoading = true
    return .run { [date = state.entryDate] send in
        await send(.saveComplete(
            Result { try await hydrationRepository.add(on: date) }
        ))
    }
```

**Rules:**
- **Capture state values into the closure** with `[amount = state.draftAmountML]` — never reference `state` inside `.run` (Swift 6 strict concurrency forbids it anyway).
- **Wrap the throwing call in `Result { ... }`** and dispatch `.completion(.success/.failure(...))` — never let an effect silently swallow errors.
- **Live values may default to mocks during development** and switch to real implementations near launch (e.g. `SubscriptionClientKey.liveValue = MockSubscriptionClient.shared` until you're ready to test against StoreKit Sandbox, then flip to `StoreKitSubscriptionClient()`).

### 10.5 Test overrides

In tests, swap implementations via `withDependencies`:

```swift
@Test
func saveSuccess() async {
    let store = await TestStore(initialState: WaterLogFeature.State()) {
        WaterLogFeature()
    } withDependencies: {
        $0.hydrationRepository = .testValue  // or a hand-rolled mock
    }
    await store.send(.save)
    await store.receive(\.saveComplete.success)
    await store.receive(\.delegate.saved)
}
```

If you need a fixture-builder mock more sophisticated than `unimplemented`, define a `.testValue` static on the protocol's `DependencyKey` next to `.liveValue`.

### 10.6 Analytics — the `.analytics` reducer modifier

Analytics lives in its own SPM target (`Sources/Analytics/`), separate from `AppDependencies`. It needs `ComposableArchitecture` for the reducer modifier, and keeping it standalone keeps `AppDependencies` free of the TCA dependency.

Three pieces:

| Type | Role |
|---|---|
| `AnalyticsService` | `@Dependency`-registered protocol with `track(_:)`, `screen(_:)`, `identify(userId:traits:)`, `reset()`. |
| `AnalyticsServiceImpl(providers: [...])` | Multiplexer — fans every command out to each registered `AnalyticsProvider` in order. The live value registers `[ConsoleAnalyticsProvider()]` in Debug and `[TelemetryDeckAnalyticsProvider]` in Release (when a TelemetryDeck app id is present in `Info.plist`). Add further providers (Sentry, etc.) by conforming to `AnalyticsProvider` and appending to the array. |
| `.analytics { state, action in ... }` | Reducer modifier that maps actions to `[AnalyticsCommand]` (`.track`, `.screen`, `.identify`, `.reset`). |

**Wiring a feature for tracking — three steps:**

1. Add `"Analytics"` to the feature target's dependencies in `Package.swift`.
2. `import Analytics` in the feature file.
3. Append `.analytics { state, action in ... }` to the reducer body, switching on the actions you want to track:

```swift
public var body: some ReducerOf<Self> {
    BindingReducer()
    Reduce { state, action in
        // ... feature logic ...
    }
    .analytics { state, action in
        switch action {
        case .onLoad:
            return [.screen(.onboarding)]

        case .nextTapped:
            return [.track(.init(
                id: .onboardingNextTapped,
                properties: [.step: .string(state.step.analyticsName)]
            ))]

        case let .delegate(.completed(result)):
            return [.track(.init(
                id: .onboardingCompleted,
                properties: [
                    .healthKitGranted:     .bool(result.healthKitGranted),
                    .notificationsGranted: .bool(result.notificationsGranted),
                ]
            ))]

        default:
            return []
        }
    }
}
```

**Two non-obvious mechanics:**

- **State in the closure is pre-base.** When the inner `Reduce` advances `state.step`, the analytics closure has already run with the *prior* step. That's the right value to record for "user tapped Skip *on* the HealthKit screen" — `state.step == .healthKit` at the moment of the tap.
- **`.delegate(...)` actions re-enter the reducer chain.** When a `.run` effect dispatches `.send(.delegate(.completed(...)))`, the new action runs through the chain again — so the `.analytics` modifier observes it on the second pass. Track completion from `.delegate(.completed(let result))` directly: both grant-flow and skip-flow paths funnel through the same delegate, so the event fires exactly once per completion regardless of how the user got there.

**Central event registry.** Add new cases to `Sources/Analytics/AnalyticsModels.swift` — never declare per-feature extensions on `AnalyticsEventId` / `AnalyticsParameterId` / `AnalyticsScreen`. The first two are `: String, Sendable` raw-value enums; give every case an explicit `snake_case` raw value so providers get stable identifiers across releases:

```swift
public enum AnalyticsEventId: String, Sendable {
    case onboardingNextTapped         = "onboarding_next_tapped"
    case onboardingHealthKitPrompted  = "onboarding_health_kit_prompted"
    case onboardingCompleted          = "onboarding_completed"
    // ...
}

public enum AnalyticsParameterId: String, Sendable {
    case step                  = "step"
    case granted               = "granted"
    case healthKitGranted      = "health_kit_granted"
    case notificationsGranted  = "notifications_granted"
}

public enum AnalyticsScreen: String, Sendable {
    case onboarding
}
```

`AnalyticsScreen` stays empty until a feature fires its first `.screen(...)`. When that happens, give it `: String, Sendable` and add the case alongside the event/parameter ids.

**View hook: `.onLoad`, not raw `.task`.** Features that fire `.screen(...)` (or any one-shot "load on appear" action) add `case onLoad` to their `Action`, dispatch it from the view with the `.onLoad { store.send(.onLoad) }` modifier, and map it to `[.screen(...)]` (or whatever) in the analytics closure. `.onLoad` is the convenience modifier from `SharedUI/View+Convenience.swift` — backed by an `@State` flag so the action fires exactly once per view identity, even if SwiftUI's underlying `.task` re-fires after backgrounding or a navigation pop+push. Use `.onLoad`, not raw `.task` or `.onAppear`, for any "load on appear" pattern (analytics or otherwise).

**Testing tracked events — fold them into the per-action tests, not a separate suite.** Wire `RecordingAnalyticsProvider` (from `AppTesting`, §16) through a real `AnalyticsServiceImpl` in *every* reducer test, including tests for actions you don't track. Recorded commands are part of an action's contract; asserting them inline with state mutations means a renamed, dropped, or accidentally-added event surfaces in the test that already exercises that action.

**For an action that emits events**, list the expected commands:

```swift
@Test("connectHealthTapped → granted: marks connected, advances to notifications, tracks prompted + resolved")
func connectHealthGrantedAdvancesAndTracks() async {
    let recorder = RecordingAnalyticsProvider()
    let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
        OnboardingFeature()
    } withDependencies: {
        $0.healthKitService = StubHealthKitService(result: .success(true))
        $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
    }

    await store.send(.connectHealthTapped) { $0.isRequestingPermission = true }
    await store.receive(\.healthAuthResponse.success) {
        $0.isRequestingPermission = false
        $0.healthKitConnected = true
        $0.step = .notifications
    }

    await store.finish()                                  // flush the analytics .run effect
    let recorded = await recorder.commands
    #expect(recorded == [
        .track(.init(id: .onboardingHealthKitPrompted)),
        .track(.init(
            id: .onboardingHealthKitResolved,
            properties: [.granted: .bool(true)]
        )),
    ])
}
```

**For an action that's intentionally not tracked**, still wire the recorder and assert `recorded == []`. The empty list locks in the "not tracked" decision so a future contributor adding a stray event fails the test that should catch it:

```swift
@Test("setting selectedSpecies binding to nil clears it (sheet dismissal); does not track")
func bindingClearsSelected() async {
    let recorder = RecordingAnalyticsProvider()
    var initial = EncyclopediaFeature.State()
    initial.selectedSpecies = goldfish
    let store = TestStore(initialState: initial) {
        EncyclopediaFeature()
    } withDependencies: {
        $0.speciesRepository = UnimplementedSpeciesRepository()
        $0.subscriptionService = UnimplementedSubscriptionService()
        $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
    }

    await store.send(.binding(.set(\.selectedSpecies, nil))) {
        $0.selectedSpecies = nil
    }

    await store.finish()
    let recorded = await recorder.commands
    #expect(recorded == [])
}
```

`await store.finish()` is mandatory before reading `recorder.commands` — the `.analytics` modifier dispatches a fire-and-forget `.run { await analyticsService.send(...) }` for non-empty command lists, and `finish()` is what waits for it. It is a no-op when no analytics effect was dispatched, so call it in untracked-action tests too for symmetry.

**Pre-base state and assertions.** The `.analytics { state, action in ... }` closure observes state *before* the inner `Reduce` mutates it. A test asserting on a state-derived analytics property records the pre-base value — for example, `.onLoad` running with an initial entitlement of `.notSubscribed` records `is_premium=false` even when the stubbed subscription service will resolve to `.lifetime` on the next reducer pass. Pin this in the test; don't expect post-fetch values.

---

## 11. SPM target visibility cheat sheet

Per STACK.md §4.1, every feature is its own SPM target. That makes Swift `internal`-by-default actually do work for you — but you have to mark the small public API surface explicitly:

| Symbol | Visibility |
|---|---|
| The `@Reducer` struct (`WaterLogFeature`) | `public` |
| `State` and `Action` types | `public` |
| `Delegate` enum | `public` |
| **Stored properties of `State`** | **unmarked (`internal`)** — reachable inside the feature target (reducer body, view, tests via `@testable import`); invisible to sibling targets |
| `init(...)` on `State` | `public` |
| Hand-picked `mutating reduce(...)` methods | `public` |
| Hand-picked `func ... -> Effect<Action>` helpers | `public` |
| Action cases | `public` (enum cases follow the enum's visibility) |
| Reducer body | `public` |
| The SwiftUI `View` (`WaterLogView`) | `public` |
| Subviews, helpers, formatters | `internal` or `fileprivate` |

The `public init() {}` on the reducer struct is required so other targets can instantiate it. The `body` being `public` is required so other targets can compose with `Scope`, `ifLet`, `ifCaseLet`.

---

## 12. File layout per feature target

```
Sources/WaterLogFeature/
├── WaterLogFeature.swift           // @Reducer + State + Action + Delegate + body + WaterLogView
├── WaterLogFeature+Effects.swift   // optional — extract long .run blocks once they grow
└── Resources/                      // optional — only if this feature owns a .xcstrings
    └── WaterLog.xcstrings

Tests/WaterLogFeatureTests/
├── WaterLogFeatureTests.swift      // TestStore tests
└── __Snapshots__/                  // swift-snapshot-testing
```

A repository / mapper / service that this feature owns goes in the same target if no other feature uses it; otherwise it lives in `Sources/AppDependencies/`.

---

## 13. Testing

Two test layers per feature: **reducer logic** via TCA's `TestStore`, and **rendered UI** via `swift-snapshot-testing`. Both use Swift Testing (`@Test`, no `@Suite` label needed — the struct name groups the suite).

> **Every code change carries its test change in the same commit.** This is non-negotiable:
> - **Bug fix →** add a regression test that *fails before the fix and passes after*. It proves the bug existed and locks it closed. A fix without a failing-then-passing test is not done.
> - **Behavior or API change →** update every affected reducer/snapshot test in the same change. Never leave a test red, never delete a test to make the suite green, and never leave a test *stale-green* (still passing only because it asserts the old behavior — e.g. an action that used to return `.none` now dispatches an effect; the old `.none` assertion must change).
> - **New action / `case` / `delegate` →** a test per branch, including guards and no-op paths (the exhaustive ethos of §13.1 applies to *coverage*, not just inline assertions).
>
> A commit that edits a reducer without touching its `*FeatureTests` is incomplete by default — call it out explicitly if a change genuinely needs no test (rare). When in doubt, the failing-test-first discipline from the bug-fix rule is the tiebreaker.

### 13.1 Reducer tests with `TestStore` (exhaustive)

> **Default to exhaustive testing.** `store.exhaustivity = .off` is an escape hatch, not a starting point.

The exhaustive pattern asserts state mutations inline in the trailing closure of every `send`/`receive`. The `TestStore` diffs the closure's resulting state against the actual reducer output — drift in either direction fails the test.

```swift
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Onboarding

@MainActor
struct OnboardingFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("connectHealthTapped → granted: marks connected, advances to notifications")
    func connectHealthGrantedAdvances() async {
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true))
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
            $0.step = .notifications
        }
    }
}
```

**Required setup:**

- **`@MainActor` on the struct** — `TestStore` is main-actor-bound when the reducer touches main-actor state (most reducers do, transitively via `@ObservableState`).
- **`init() { uncheckedUseMainSerialExecutor = true }`** — forces all async work onto the main serial executor for the duration of the test. Eliminates non-deterministic action ordering when an effect dispatches multiple actions. Provided by `swift-concurrency-extras` via `ComposableArchitecture`'s re-export — no extra import.
- **Hand-rolled stub services** for `withDependencies:` overrides. Define `private struct StubHealthKitService: HealthKitService { ... }` at the bottom of the test file. Keep them simple — one `Result<Bool, StubError>` field is enough for happy/sad path coverage. `StubError` and the canonical `Unimplemented<Service>`/`Inert<Service>` stubs for every `AppDependencies` protocol live in the **`AppTesting`** package target (see §16) — don't redeclare them inline.
- **Same-file `@testable import <Feature>`** — exposes `internal` State stored properties so the trailing closure can write `$0.foo = bar` directly.

**Action-case keypath chains:**

- `await store.receive(\.delegate.completed)` requires `Delegate` to be `@CasePathable` (the `@Reducer` macro covers `Action`, but nested enums like `Delegate` need it explicitly).
- For `Result<Bool, Error>` action payloads, write `Result<Bool, Error>` — **not `Result<Bool, any Error>`**. The `any` form prevents CasePaths from inferring `\.healthAuthResponse.success` and produces a "Generic parameter 'Value' could not be inferred" error.
- To assert payload equality on a delegate action: `await store.receive(\.delegate.completed, expectedPayload)`. The two-argument form takes the expected value (must be `Equatable`) — note that this form does *not* take a state-mutation closure. The closure form (`receive(\.foo) { state in ... }`) is for state mutations only; the second-arg form is for payload equality.

**When to drop exhaustivity:**

Setting `store.exhaustivity = .off` is acceptable only when:
- The reducer fans out to many small state changes you genuinely don't care about (rare).
- Cross-feature integration tests where the parent doesn't own all the children's state.

In every other case, exhaustive is the contract — the test is a complete spec of "what this action does to state, plus what effects fire."

### 13.2 Snapshot tests

Suite-level traits and parameterized tests (per `swift-snapshot-testing`'s own Swift Testing examples):

```swift
#if os(iOS)
import ComposableArchitecture
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Onboarding

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct OnboardingFeatureSnapshotTests {

    @Test(arguments: OnboardingFeature.Step.allCases, Theme.allCases)
    func snapshot(step: OnboardingFeature.Step, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = Store(
                initialState: OnboardingFeature.State(startingOn: step),
                reducer: { OnboardingFeature() }
            )
            let host = UIHostingController(
                rootView: OnboardingView(store: store)
                    .preferredColorScheme(theme.colorScheme)
            )
            host.overrideUserInterfaceStyle = theme.uiStyle

            assertSnapshot(
                of: host,
                as: .image(
                    on: device.config,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(step.label)-\(theme.label)-\(device.label)"
            )
        }
    }
}
#endif
```

**Required setup:**

- **`#if os(iOS)`** — snapshot tests use `UIHostingController` and `UIKit`, both iOS-only. The guard lets the file compile in any cross-platform toolchain run while skipping at runtime where UIKit isn't available.
- **`@Suite(.serialized, .snapshots(record: .missing))`**:
  - `.serialized` — runs tests in declaration order, one at a time. `UIHostingController`-driven rendering touches main actor + offscreen window state in ways that don't parallelize cleanly.
  - `.snapshots(record: .missing)` — sets recording strategy at suite level: record any snapshot that's missing on disk; diff existing references. This is the modern API; replaces per-call `record:` flags. To re-record after intentional UI changes, switch one run to `.snapshots(record: .all)`, regenerate, then revert.
- **Parameterized `@Test(arguments:)`** — Cartesian product produces one test case per `(step, theme)` combination. Each appears separately in the test report and can be re-run individually. Swift Testing's `arguments:` overload tops out at 2 collections; for a 3rd dimension (device), use an inner `for` loop with distinct `named:` parameters so each combination still gets its own reference image.
- **`Sendable` conformance** on parameterized argument types — Swift Testing requires it. Simple enums with no associated values get this for free if you mark them `: Sendable` (or use raw-value enums which inherit it).

**Coverage matrix (per [STACK.md](STACK.md) §3.4 / §10):**

Every feature view × every meaningful state × {light, dark} × {iPhone, iPad}. The Onboarding suite produces 5 steps × 2 themes × 2 devices = 20 reference images.

**Reference images** live in `Tests/<Feature>Tests/__Snapshots__/`. Commit them so CI diffs against the baseline. Inspect on first generation — the helper `.snapshots(record: .missing)` will silently capture whatever the first run produces, including unintentional layout bugs.

#### 13.2.1 Full-height snapshots for scrollable screens

Onboarding screens fit in a single device viewport, so `assertSnapshot(of: host, as: .image(on: device.config, ...))` works — the captured image equals the device's screen size and shows everything.

**Scrollable screens (paywall, settings, encyclopedia, anywhere a `ScrollView` wraps the content) require a different shape.** `swift-snapshot-testing`'s three layout strategies all break against `ScrollView`:

- `.image(on: device.config, ...)` clips to the device viewport — content below the fold is missing.
- `.image(layout: .sizeThatFits, ...)` (SwiftUI overload) calls `host.sizeThatFits(in: CGSize.zero)` internally; `ScrollView` returns zero because it declines to declare an intrinsic size, and the test fails with *"No image could be generated for this view as its size was zero."*
- `.image(layout: .fixed(width:height:), ...)` clips at the height you guess — and you don't know the right height.

**Heuristics that don't work** (and we tried, so don't waste time on these):
- Walking the view hierarchy to find the inner `UIScrollView` and reading `contentSize.height` — `NavigationStack` inserts its own scroll container with a `contentSize` that matches its bounds, so "largest contentSize" picks the wrong one and "deepest vertical" varies between iOS releases. SwiftUI's lazy rendering can also under-report `contentSize` when the host frame is clamped to the simulator screen.
- Pre-measuring with `host.view.systemLayoutSizeFitting(.compressedSize, .required, .fittingSizeLevel)` — `ScrollView` accepts any vertical proposal, so the measurement is unstable.
- `host.sizingOptions = [.intrinsicContentSize]` — propagates SwiftUI's intrinsic size, which `ScrollView` declines to define. Doesn't fix the root issue.

**The reliable shape: extract the content into its own `View`, then snapshot that directly.**

The runtime view wraps content in `NavigationStack { ScrollView { ... } }` for scrolling and toolbar chrome. The test target wants the inner `VStack` of sections, which has a definite intrinsic content size and snapshots cleanly via `.sizeThatFits`. Refactor the feature so that inner content lives in a separate `internal` view:

```swift
public struct PaywallView: View {

    @Bindable var store: StoreOf<PaywallFeature>

    public init(store: StoreOf<PaywallFeature>) { self.store = store }

    public var body: some View {
        NavigationStack {
            ScrollView {
                PaywallScreenContent(store: store)
            }
            .background(.background)
            .toolbar { ... ✕ button ... }
            .overlay { ... loading spinner ... }
        }
        .onLoad { store.send(.onLoad) }
    }
}

/// The full vertical stack of sections — extracted from `PaywallView` so snapshot
/// tests can render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s lack of intrinsic content size. `internal` so `@testable import`
/// exposes it to the test target.
struct PaywallScreenContent: View {

    @Bindable var store: StoreOf<PaywallFeature>

    var body: some View {
        VStack(spacing: 28) {
            hero
            comparisonCards
            galleryStrip
            // ... every section ...
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }
    // ... section helpers as private vars ...
}
```

Then the snapshot test renders the SwiftUI `View` directly — not a `UIHostingController` — using the `.sizeThatFits` SwiftUI strategy with a width-pinning `.frame`:

```swift
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct PaywallFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.subscriptionService = InertSubscriptionService()
            } operation: {
                Store(
                    initialState: variant.state,
                    reducer: { PaywallFeature() }
                )
            }
            let view = PaywallScreenContent(store: store)
                .frame(width: device.width)
                .background(.background)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(variant.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    enum DeviceConfig: String, CaseIterable, Sendable {
        case iPhone, iPad
        var width: CGFloat {
            switch self {
            case .iPhone: return 390   // iPhone 13 Pro
            case .iPad:   return 1024  // iPad Pro 12.9 portrait
            }
        }
        var label: String { rawValue }
    }
    // ... Variant + Theme enums ...
}
```

**Why each piece matters:**

- **`PaywallScreenContent` (or `<Feature>ScreenContent`) is the snapshot unit.** A `VStack` of sections has a real intrinsic vertical size; `ScrollView` does not. Move scroll/toolbar/`.onLoad` chrome to the outer wrapper view.
- **`.frame(width: device.width)`** pins the width so layout reflects the form factor; height is unconstrained so `.sizeThatFits` returns the natural content height for that width.
- **`.background(.background)`** ensures the snapshot has a solid backdrop. Without it, `.sizeThatFits` may render a transparent canvas and the diff against the reference becomes flaky.
- **`.environment(\.colorScheme, theme.colorScheme)` AND `.preferredColorScheme(theme.colorScheme)`** — both are needed. `.preferredColorScheme` only takes effect inside a `WindowGroup` chain; the `environment` override directly sets the color scheme for views rendered through `ImageRenderer` / `.sizeThatFits` paths.
- **`traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)`** propagates the trait through to UIKit-bridged views (`Material`, asset-catalog colors) so they render the right variant.
- **No `UIHostingController`, no `UIWindow`, no scroll-view hierarchy walking.** All three are sources of fragility — drop them.

**Trade-off accepted:** the snapshot does not include the `NavigationStack` toolbar (the ✕ button, navigation title). That chrome is part of the outer `PaywallView` wrapper which is no longer in the snapshot. Visual regressions on toolbar items aren't caught by these tests — assert their presence in reducer tests via the action they emit (`closeTapped → delegate(.dismissed)`), not visually. For features where the toolbar contents *are* the regression surface (e.g., a navigation bar with custom title artwork), add a separate `<Feature>ToolbarSnapshotTests` suite that hosts just the toolbar in a fixed-size `.frame`.

**Defensive dependency override.** When the wrapper's `.onLoad { store.send(.onLoad) }` is gone, the inner `PaywallScreenContent` doesn't trigger any async work — but if you ever add a `.task`, `.onAppear`, or `.onLoad` to the inner content, async state mutation can flake the snapshot. Override the relevant `@Dependency` clients with stubs whose async methods suspend forever via `await withCheckedContinuation { (_: CheckedContinuation<Entitlement, Never>) in }`. That guarantees no state mutation between the first frame and snapshot capture.

**`@Shared(.appStorage(...))` requires a single `UserDefaults` instance per suite.** When a feature's `State` contains a `@Shared(.appStorage(...))` property, the snapshot test must override `$0.defaultAppStorage` inside `withDependencies`. The `UserDefaults` object **must be a `static let`** on the test struct — not a fresh `UserDefaults(suiteName:)` call per test invocation. The `@Shared` framework tracks store objects by suite name; if it sees a new object for an already-registered suite, it records an issue and fails the test. Use a UUID in the suite name to isolate from production state:

```swift
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct SettingsFeatureSnapshotTests {

    private static let snapshotDefaults = UserDefaults(
        suiteName: "SettingsFeatureSnapshotTests.\(UUID().uuidString)"
    )!

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.defaultAppStorage = Self.snapshotDefaults
                // ...
            } operation: {
                Store(initialState: variant.state, reducer: { SettingsFeature() })
            }
            // ...
        }
    }
}
```

Non-parameterized reducer tests (§13.1) that each run in their own `withDependencies` block can safely call `UserDefaults(suiteName: Self.uniqueSuite())!` inline because each test gets a unique suite name — no reuse means no "new store object for an existing suite" conflict.

**Multi-line `Text` views need `.fixedSize(horizontal: false, vertical: true)`.** Under the `.sizeThatFits` strategy, `Text`'s parent often proposes an ambiguous height (zero or compressed). Without the fixed-size modifier, `Text` collapses to a single line and tail-truncates instead of wrapping — the symptom is *"Your aquarium, cust…"* in the snapshot where the runtime app shows the wrapped two-line title. Apply the modifier to every text that should wrap, including hero titles/subtitles, multi-line button labels, disclosure copy, and any subtitle inside a constrained `HStack` (e.g., a row's text next to an icon). The modifier means "use the natural multi-line height at the proposed width" — it doesn't break runtime layout because the runtime view inside `ScrollView` already gets a definite-width proposal. Card body copy that's already wrapped via `.fixedSize` at runtime (e.g., feature-list strings inside cards) doesn't need to be touched — only the texts that lived in flexible-height containers.

**When the runtime view has no `ScrollView` or `NavigationStack`** (e.g., Onboarding's full-screen `TabView`), the original `UIHostingController` + `.image(on: device.config, ...)` shape from §13.2 is fine. The extraction-and-`.sizeThatFits` shape only applies when the content is taller than the viewport.

#### 13.2.2 Snapshotting alert states

`SwiftUI.alert(_:)` and `confirmationDialog(_:)` present via `UIAlertController` / `UIWindow` overlays — a separate window outside the host view's layer tree. `UIHostingController.snapshotView(afterScreenUpdates:)` (which `swift-snapshot-testing`'s `.image(on:)` uses) captures the host view's tree only, so **the system alert is invisible in the resulting image**. The reducer test asserts the right `AlertState` was constructed via `expectedErrorAlert(title:message:)` from `AppTesting` (per §13.1), but the visual baseline shows just the dimmed underlying screen with no alert card.

**Heuristics that don't work** (and we tried, so don't waste time on these):

- `.regularMaterial` / `.ultraThinMaterial` for the card background — relies on backdrop blur, which is spotty under `UIHostingController.snapshotView` and often renders as transparent.
- `content.overlay { ... }` for the dimmer + card — `.overlay` sizes to the content frame, which under a `NavigationStack` competes with safe-area insets and can render at zero or clipped size. The card text shows but the dimmer and card chrome don't.

**The reliable shape: the `SnapshotAlertOverlay` `ViewModifier` from `AppTesting`** — wraps content in a `ZStack` and draws an opaque alert card. See §16.

The runtime view keeps `.alert($store.scope(state: \.errorAlert.alert, action: \.errorAlert.alert))` per §6.3 — that's what users see. The snapshot test wraps the inner content view (e.g. `<Feature>Content` per §13.2.1) with `SnapshotAlertOverlay` parameterized for the feature's title / message:

```swift
// In <Feature>FeatureSnapshotTests.swift
import AppTesting

let host = UIHostingController(
    rootView: WaterLogContent(store: store)
        .modifier(SnapshotAlertOverlay(
            showing: variant == .errorAlert,
            title: WaterLogFeature.errorTitle,
            message: WaterLogFeature.logFailedMessage
        ))
        .preferredColorScheme(theme.colorScheme)
)
```

`okTitle` defaults to `ErrorAlert.okTitle` from `SharedUI`, so callers usually don't pass it.

**Why each piece of the modifier matters** (lifted from [`Sources/AppTesting/SnapshotAlertOverlay.swift`](../Sources/AppTesting/SnapshotAlertOverlay.swift)):

- **`ZStack { content; dimmer; alertCard }`** — wrapping at the modifier level (rather than `content.overlay { ... }`) gives the dimmer and card a sibling layout context with the content. Safe-area math from any enclosing `NavigationStack` doesn't shrink the dimmer to zero.
- **`Color.black.opacity(0.4).ignoresSafeArea()`** — opaque enough to read as "modal blocker," ignores safe areas so it covers the entire device viewport including the navigation bar region.
- **`Color(uiColor: .secondarySystemBackground)` for the card** — solid, light-grey-on-light / dark-grey-on-dark, no material blur dependency. Drops the `.regularMaterial` that doesn't render reliably under `snapshotView`.
- **Hardcoded 270 pt width** — matches the iOS system alert width on iPhone. Cards stay the same width on iPad (iOS system alerts also stay narrow on iPad), so a single value works across the device matrix.
- **`.shadow(color: .black.opacity(0.25), radius: 16, y: 6)`** — visual separation from the dimmer; without it, on dark backgrounds the card edge can disappear.
- **Title / message come from the feature's `static let` localized constants** (`WaterLogFeature.errorTitle`, `WaterLogFeature.logFailedMessage` per §14.2) — not hardcoded English. The snapshot reflects the same localized copy the system alert would show.

**Trade-off accepted:** the snapshot card is an approximation of the iOS system alert chrome, not a pixel-perfect match. Visual regressions on the actual `UIAlertController` rendering (e.g. an iOS 26 redesign) aren't caught by these tests. That's fine — the alert chrome is OS-controlled anyway; what we want to catch is regressions in the *content* (wrong title, wrong message, wrong OK label) and the test does that. For features where the alert content is critical, this is enough; for features where the visual fidelity of the system alert matters, manual TestFlight verification is the canonical check.

**The errorAlert variant's pre-set `state.errorAlert.alert = AlertState { ... }`** stays in place — it ensures the reducer's view layer (which has the real `.alert(...)` modifier) would render at runtime. The system alert tries to present, fails to capture, and the synthetic overlay shows on top of nothing. No interaction; both paths coexist.

### 13.3 Test-only access on `State`

Test files use `@testable import <Feature>` to reach `internal` symbols. State stored properties are `internal` (per §3) so the trailing-closure form `{ $0.foo = ... }` works directly. Convenience inits like `init(startingOn step: Step)` are also `internal` — fine for tests, hidden from sibling features.

**Don't expose stored properties as `public`** just to make tests easier. The package boundary is the encapsulation; `internal` + `@testable` is the canonical pairing.

### 13.4 Every test target must be listed in `AllTests.xctestplan`

When you add a new `.testTarget(...)` to `Package.swift`, add a matching entry to `Tests/AllTests.xctestplan` in the **same change**. The xctestplan is the canonical "all tests" run target — anything not listed there silently doesn't run when developers (or CI) hit ⌘U on the AllTests scheme. A test target that builds and passes its own `swift test` invocation but isn't in the xctestplan is invisible to the team's actual test workflow, which means it rots until someone notices a regression in production.

The entry shape:

```json
{
  "target" : {
    "containerPath" : "container:",
    "identifier" : "<Name>Tests",
    "name" : "<Name>Tests"
  }
}
```

`containerPath` is always `"container:"` (the package itself); `identifier` and `name` both match the `name:` argument of the `.testTarget(...)` declaration in `Package.swift`. The two strings are duplicated by Xcode's tooling — keep them in sync.

**PR-review heuristic:** every `.testTarget(name: "FooTests", ...)` line in `Package.swift` must appear in `Tests/AllTests.xctestplan`. Treat a missing entry as a build failure — it's the equivalent of code that compiles but isn't reachable from `main`. The same rule applies to *renaming* a test target: update both files in lockstep.

### 13.5 End-to-end UI tests (XCUITest) — accessibility identifiers

The third testing layer is **XCUITest** (`PixfinUITests/`), driving the real built app on the simulator. The e2e *infrastructure* — the target + test plan, determinism, the SpriteKit caveat, the DEBUG permission mocks — lives in [STACK.md](STACK.md) §10.1. This section is the *authoring* contract: making a feature's views drivable.

**Every interactive control a test needs gets a stable `accessibilityIdentifier`.** XCUITest can select by visible text, but text is brittle — it breaks on copy edits and won't survive localization. `accessibilityIdentifier` is the gold standard.

**Identifiers live in one central registry, namespaced per feature** — `Sources/SharedUI/AccessibilityID.swift`, a `public enum AccessibilityID` with a nested enum per feature. This mirrors the central analytics-id registry (§10.6 / `AnalyticsModels.swift`): never declare identifier strings ad-hoc in feature targets. Every feature already depends on `SharedUI` — and so does the `PixfinUITests` target, so tests reference the same constants type-safely.

```swift
public enum AccessibilityID {
    public enum Onboarding {
        public static let root = "onboarding"
        public static let healthKitConnect = "onboarding.health-kit.connect"
        // …
    }
}

// In the view:
Button { store.send(.connectHealthTapped) } label: { /* … */ }
    .accessibilityIdentifier(AccessibilityID.Onboarding.healthKitConnect)
```

**Rules:**

- **Reference the constants, not the literals.** Tests link `SharedUI` and use `AccessibilityID.Onboarding.*`, so renaming a value updates app + test in lockstep. The string *values* still matter as the on-screen contract — freeze a shipped value the same way as analytics ids and `Species.id`.
- **What to tag:** every interactive control a test drives (buttons, text fields, toggles, tab items) plus a per-feature root anchor for "is this screen shown" checks. **Icon-only controls are the priority** — an `Image(systemName:)` button has no text, so text selectors *can't* reach it. Decorative images stay `.accessibilityHidden(true)`.
- **Adding an identifier needs no Swift unit test.** It renders nothing, so snapshot baselines are unchanged and reducer behavior is identical — a genuine "needs no test" case (flag it explicitly per §13). The **XCUITest is the verification**, run in Xcode after the app is rebuilt.
- **Cover scenarios, not just the happy path.** Each screen gets a test per meaningful path — e.g. onboarding has a *grant* test (taps the real Connect/Allow CTAs), a *skip* test ("Not Now"), and a first-launch-scene check. The permission CTAs are deterministic only because their services are mocked in DEBUG (STACK.md §10.1).
- **Branches the UI can't reach belong in `TestStore`, not XCUITest.** With the DEBUG permission mocks always granting, the *denied* and *error-alert* paths aren't reachable from the UI — cover them in reducer tests with a denying/throwing stub (§13.1). The two layers are complementary, never redundant.

#### 13.5.1 SwiftUI → XCUITest element-query gotchas

SwiftUI's accessibility tree doesn't map 1:1 to the XCUITest element types you'd expect — `.accessibilityIdentifier` doesn't always land where you think, and one SwiftUI control can surface as several elements (or none). Every trap below has actually bitten Pixfin's suite. **When an element "isn't found" or a count is wrong, dump `print(app.debugDescription)` from the test first** — it prints every element's type / id / label and makes the cause obvious in seconds (it's how each of these was diagnosed).

- **Anchor a feature's root id on a real accessibility element, never a bare `VStack`/`HStack`.** `.accessibilityIdentifier` on a *non-element container* propagates down and **overrides every descendant leaf's id** — a root id on a sheet's content `VStack` silently rewrote the Log-button / count / hero-icon ids all to the container's value (and re-exposed an `.accessibilityHidden` image). Put root anchors on a `ScrollView` or `List`/`CollectionView` — an element that holds the id itself and doesn't leak it into children (Tank's root is on its `ScrollView`; WaterLog's is on its `List`).

- **A row's `.accessibilityIdentifier` doesn't reach the `.cell`.** `app.cells.matching(identifier:)` returns 0. Make a *non-interactive* row queryable by collapsing it to one element — `.accessibilityElement(children: .combine)` + the id — then query `app.descendants(matching: .any).matching(identifier:)`. **Never combine an interactive row** (one containing a `DatePicker`/`Toggle`) — combining destroys the child controls; count a distinctive child instead (below).

- **A `List` section header is itself a `.cell`.** So `app.cells` is offset (4 cells for 3 rows) and `app.cells.firstMatch` is the header (no swipe actions — a swipe there does nothing). Skip it: `…cells.element(boundBy: 1)`.

- **A sheet presented over another sheet keeps *both* in the tree.** `app.cells` / `app.switches` / `app.datePickers` span the presenter underneath too — scope to the target list: `app.collectionViews[<rootId>].cells.element(boundBy:)`.

- **A SwiftUI `Toggle` surfaces as two nested `Switch` elements** → `app.switches.count` is *double* the toggle count. Count a one-per-row control instead (Pixfin counts reminder rows via `app.datePickers`).

- **XCUITest counts only on-screen elements.** A list that grows unbounded across runs (e.g. a persisted `@Shared` slice) scrolls past the viewport and the count goes stale — reset it to a known small state in the launch hook; never assert a count on a scrolling list.

- **A button that swaps its label for a spinner** (`if isLoading { ProgressView() } else { Text(…) }`) goes nameless for VoiceOver *and* may expose no id-bearing element to XCUITest. Keep an always-present label with the spinner overlaid — `Text(…).opacity(isLoading ? 0 : 1).overlay { if isLoading { ProgressView() } }` — which fixes both the §6.9 nameless-while-loading issue and the query. (Pinning `.accessibilityLabel` per §6.9 covers the VoiceOver half alone.)

**Shared helpers live on `PixfinUITestCase`** (don't re-roll them per suite): `element(_:)` / `tapAny(_:)` — type-agnostic id lookup via `descendants(matching: .any)`, for elements that aren't `.buttons`/`.cells` or whose type is uncertain; `assertCount(_:equals:)` / `assertLabelChanges(_:from:)` — `XCTNSPredicateExpectation` waits for an async count/label change (the UI lags the tap when a write goes through an effect). Drive deterministic state through DEBUG `UITestLaunchArgument` flags applied in `AppLaunch.bootstrap()`; never depend on state persisted from a prior run (§13.5.2, STACK.md §10.1).

#### 13.5.2 Determinism: every persisted `@Shared` slice is reset at launch

The simulator keeps the App-Group container and `UserDefaults` between launches, so a persisted `@Shared` slice written by one test survives into the next — silent cross-run contamination. A leftover hydration log skews a water-bar count; a persisted premium entitlement makes a "free tier" test pass spuriously; accumulated reminders scroll off-screen and throw off counts. **An e2e test must never depend on what a prior run left behind.**

The rule: **every persisted slice is wiped to its default on every UI-test launch, before any seeding.** `PixfinUITestCase.launch()` sets an always-on `uiTestRun` flag, and `AppLaunch` keys a single `resetPersistedSharedState()` off it that resets *all* persisted slices — `currentTank`, `hydrationLog`, `iapEntitlements`, `soundEnabled`, `daysActive`, the lifetime counters, `hasSeenOnboarding`, the water-reminders file — to the DEBUG `default:` from `SharedKeys.swift`. The seed flags (`seedActiveTank`, `seedWaterLog`, `premiumEntitlement`, …) then layer *positive* state on top. Net effect: a test gets exactly what it seeds and nothing else.

Authoring consequences:

- **Seed flags only add — they never reset.** `seedWaterLog` seeds 3 entries and does *not* clear reminders (the baseline already did). Don't reintroduce per-flag resets; the reset belongs in one place, `resetPersistedSharedState()`.
- **A new persisted `@Shared` key must be added to `resetPersistedSharedState()` in the same change**, or it can leak across runs. The lone exception is the in-memory `galleryRecords` slice — it resets itself each launch (and `AppLaunch` re-seeds it).
- **There is no "reset" flag.** The clean slate is unconditional, so create-tank tests just `launch(onboardingSeen:)` — the empty Tank is the default, no `resetTankState` needed.

---

## 14. Localization

Pixfin uses **per-feature String Catalogs** ([STACK.md](STACK.md) §3.3): each feature target owns `Sources/<Feature>/Resources/Localizable.xcstrings`. Every feature's catalog uses the same filename (`Localizable.xcstrings`) — there is no collision because each catalog is isolated inside its own target's `Bundle.module`. Naming the file `Localizable` matches SwiftUI's default `tableName: nil` lookup, so view code stays terse.

### 14.1 The default-table convention

SwiftUI's `Text(_ key:bundle:)` and Swift's `String(localized:bundle:)` both default to **`tableName: nil`** → the `Localizable` table. Because our per-feature file *is* `Localizable.xcstrings`, the defaults work. Call sites just pass `bundle: .module`:

```swift
Text("Onboarding.Concept.Title", bundle: .module)
```

```swift
String(
    localized: "Onboarding.Error.HealthKit",
    bundle: .module
)
```

No `tableName:` argument, no helper wrapper, no boilerplate.

### 14.2 Exposing localized strings to tests

Localized strings used in `state.errorMessage` (or any `String?` field tests need to assert on) must be exposed as static constants on the feature so tests can reference the same value the reducer set:

```swift
extension OnboardingFeature {
    static let healthKitErrorMessage = String(
        localized: "Onboarding.Error.HealthKit",
        bundle: .module
    )
    static let notificationsErrorMessage = String(
        localized: "Onboarding.Error.Notifications",
        bundle: .module
    )
}
```

**Why this is mandatory for tests:** `Bundle.module` is resolved per-module by SPM. Inside `Onboarding`, `Bundle.module` points at Onboarding's resources bundle; inside `OnboardingTests`, `Bundle.module` points at the tests' own (empty) bundle. A test that tries to recreate the localized string with `String(localized: ..., bundle: .module)` will look up against the wrong bundle and get the raw key. Routing through the static constant inherits the correct bundle resolution from the feature target's compilation context.

The reducer assigns from the constant:

```swift
case .healthAuthResponse(.failure):
    state.errorMessage = OnboardingFeature.healthKitErrorMessage
    return .none
```

The test asserts against the constant:

```swift
await store.receive(\.healthAuthResponse.failure) {
    $0.isRequestingPermission = false
    $0.errorMessage = OnboardingFeature.healthKitErrorMessage
}
```

### 14.3 Localization checklist

- [ ] Per-feature catalog file named `Sources/<Feature>/Resources/Localizable.xcstrings` (literally `Localizable`, regardless of feature name — each target has its own bundle so files don't collide).
- [ ] Declared as `.process("Resources")` resource in `Package.swift`.
- [ ] Every user-facing `Text` / `Label` / alert title uses `bundle: .module`, no hardcoded literals.
- [ ] Localized strings assigned to State fields are exposed as `static let` constants on the feature for test reference (per §14.2).
- [ ] Snapshot tests render translated strings, not keys.

### 14.4 Anti-patterns

- ❌ **`Text("key")` with no bundle.** Without `bundle: .module`, SwiftUI looks at the main app bundle, which doesn't have the feature's catalog. Always pass `bundle: .module`.
- ❌ **Renaming the file to `<Feature>.xcstrings`.** Looks more "namespaced" but creates a custom table name (`<Feature>`) that every call site must thread through `tableName:`. Pure boilerplate cost; the per-target `Bundle.module` already namespaces strings cross-target. STACK.md §3.3 mandates `Localizable.xcstrings` per feature.
- ❌ **Hardcoding English strings in tests.** `$0.errorMessage = "Couldn't connect to Apple Health…"` looks fine until you add Spanish — now the test fails on locale change, not on a real bug. Always reference the constant.

### 14.5 Info.plist strings — `InfoPlist.xcstrings`, not bare xcconfig values

User-facing values that surface through Info.plist (permission prompts, app display name, copyright, etc.) live in **`<Target>/Localization/InfoPlist.xcstrings`**, never as bare `INFOPLIST_KEY_*` values in xcconfig files or pbxproj build settings.

**Per Apple target, one catalog at the target's source root:**

```
App/Localization/InfoPlist.xcstrings        // iOS app target
Widget/Localization/InfoPlist.xcstrings     // widget extension target (when needed)
Watch/Localization/InfoPlist.xcstrings      // watchOS target (when needed)
```

Each catalog is added to *its own target's* resources — they don't collide because the iOS app, widget, and watch each ship their own Info.plist.

**Keys that belong in the catalog (any user-facing Info.plist value):**

- All `NS*UsageDescription` strings — `NSHealthShareUsageDescription`, `NSHealthUpdateUsageDescription`, etc. These appear inside iOS system permission sheets and must localize per-locale.
- `CFBundleDisplayName` — the home-screen / widget-picker / watch-app-list label. The value the user reads when they look for the app. Keep `CFBundleName` here too as a fallback (iOS reads `CFBundleDisplayName` first, then falls back to `CFBundleName`).
- `NSHumanReadableCopyright` — if non-empty.

**Keys that stay in xcconfig (non-localizable, structural):**

- `UIApplicationSceneManifest_Generation`, `UIStatusBarStyle`, `UISupportedInterfaceOrientations`, `UILaunchScreen_Generation` — booleans / enums, not user-visible text.
- `WKCompanionAppBundleIdentifier` — internal identifier wiring on the watch target.
- `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION` — derived build metadata.

**Why xcconfig values can't be localized:** an `INFOPLIST_KEY_NSHealthShareUsageDescription = …` line in an xcconfig is the *literal* string baked into Info.plist at build time. iOS has no way to swap it per locale. The xcstrings catalog provides the per-locale lookup; iOS resolves the catalog entry first and only falls back to the xcconfig value if no catalog match exists.

**Mixing both is fine.** A common safe pattern: keep an English fallback in xcconfig (so the build succeeds even before the catalog is wired into the target's resources) and put the canonical localized values in the catalog (which override at runtime when present). The xcconfig comment must say so explicitly so future contributors know the catalog is the source of truth.

**Anti-patterns:**

- ❌ **Bare `INFOPLIST_KEY_NSHealthShareUsageDescription` in xcconfig with no catalog entry.** Ships only English. Fails App Store review for localized markets the moment Pixfin adds a non-English locale.
- ❌ **`CFBundleDisplayName = "PixfinWidget"` hardcoded in pbxproj.** The widget-picker label is user-facing, so it must localize. Move the value into a `Widget/Localization/InfoPlist.xcstrings` and let `INFOPLIST_KEY_CFBundleDisplayName` either reference it via the catalog or stay only as an English fallback.
- ❌ **One shared catalog across all targets.** Each target has its own Info.plist, so each needs its own InfoPlist.xcstrings. Don't symlink, don't `#include`, don't try to share. Duplicate the small set of keys that genuinely repeat across targets.

---

## 15. Checklist for a new feature

- [ ] One `*Feature.swift` file with `@Reducer struct`, `@ObservableState struct State`, `enum Action: BindableAction, Sendable`, and `enum Delegate: Equatable` (if it has any cross-feature events).
- [ ] **Stored properties in `State` are unmarked (`internal`)** — never `public` (don't leak across targets), never `fileprivate` (don't break `TestStore` exhaustive testing or in-target consumption from views/tests).
- [ ] All side effects go through `@Dependency` — no inline `URLSession`, `HKHealthStore`, `Transaction.currentEntitlements`.
- [ ] The reducer never handles its own `delegate(...)` cases; only the parent does.
- [ ] If a parent needs to push a value into this feature's already-mounted state, you exposed a `public mutating func reduce(...)` for it — not raw cross-target property writes.
- [ ] Errors flow through a `Result.failure → ErrorAlert` path; no silent failures.
- [ ] If the feature is a list-detail flow, you authored a `*NavigationStackFeature` to own the path and intercept child delegates.
- [ ] If the feature is presentable from anywhere (paywall, encyclopedia), it depends on **zero other feature targets**.
- [ ] Unit tests are **exhaustive** (no `exhaustivity = .off`): every `Action` case that mutates state has a `TestStore.send { $0.foo = ... }` covering it; every effect has `TestStore.receive` for both success and failure paths (per §13.1).
- [ ] Snapshot tests in both light and dark, both iPhone and iPad size classes (per STACK.md §10 and §13.2).
- [ ] Interactive controls (buttons, fields, toggles, tab items — especially icon-only ones) carry an `accessibilityIdentifier` from the central `AccessibilityID` registry so XCUITest e2e tests can drive them; cover the meaningful scenarios per screen, not just the happy path (per §13.5).
- [ ] If the feature has motion/animation, `accessibilityReduceMotion` is observed in the view and threaded through `State` (never read from `UIAccessibility`/`traitCollection` in a reducer or scene); vection-inducing motion is suppressed under it with an equivalent non-motion cue preserved; the RM path has a reducer test, or the change explicitly flags it as render-side manual-verify (per §6.8).
- [ ] VoiceOver reads correctly (per §6.9): decorative imagery is `.accessibilityHidden(true)`, every actionable control stays labeled (including loading states), screen titles are `.isHeader`, selectable cells announce selection via `.accessibilityAddTraits(.isSelected)`, and in-place navigation moves `@AccessibilityFocusState` to the new screen. View-only → no Swift test; flag it for manual Accessibility-Inspector / VoiceOver verification.
- [ ] If the feature has user-facing strings, the catalog is at `Sources/<Feature>/Resources/Localizable.xcstrings` and every `Text` / `Label` call passes `bundle: .module` (per §14.1). Strings used by the reducer (e.g. `state.errorMessage`) are exposed as `static let` constants on the feature for tests to reference (per §14.2).
- [ ] If the feature emits analytics events, you appended `.analytics { state, action in ... }` to the reducer body, added new cases (with explicit `snake_case` raw values) to `Sources/Analytics/AnalyticsModels.swift`, and added `"Analytics"` to the feature target's dependencies in `Package.swift` (per §10.6).
- [ ] One-shot startup actions (analytics screen events, initial loads, etc.) are dispatched from the view via `.onLoad { store.send(.onLoad) }` from `SharedUI/View+Convenience.swift` — never raw `.task` or `.onAppear` (per §10.6).
- [ ] Every reducer test wires `RecordingAnalyticsProvider` through a real `AnalyticsServiceImpl`. Tracked actions assert the expected `[AnalyticsCommand]`; untracked actions assert `recorded == []` to lock in the "not tracked" decision. No analytics-only test suite (per §10.6 / §16).

---

## 16. The `AppTesting` package target

Shared testing helpers live in [`Sources/AppTesting/`](../Sources/AppTesting/) — its own SPM target, declared in `Package.swift` as a regular `.target` (not a `.testTarget`) so any test target can declare it as a dependency. Only test targets list it in their `dependencies:` array; production code never depends on it.

What it provides:

| Helper | Purpose |
|---|---|
| `Theme` (light/dark) | Snapshot test parameter axis — `colorScheme`, `uiStyle`, `label`. iOS-only. |
| `DeviceConfig` (iPhone/iPad) | Snapshot test parameter axis — exposes both `config: ViewImageConfig` (for `.image(on:)` per §13.2) and `width: CGFloat` (for `.image(layout: .sizeThatFits)` per §13.2.1). iOS-only. |
| `StubError` | A trivial `Error, Equatable, Sendable` enum (`case boom`) for failure-path stubs. |
| `expectedErrorAlert(title:message:)` | Builds the `AlertState<ErrorAlert.Action.Alert>` that `ErrorAlert.show(title:message:)` produces. Use in reducer tests asserting on `state.errorAlert.alert` (§13.1). |
| `SnapshotAlertOverlay` | The `ViewModifier` that draws a synthetic alert card for snapshot tests of `.alert(_:)` states (§13.2.2). |
| `Inert<Service>` for every `AppDependencies` protocol and `Analytics.AnalyticsService` | Async methods suspend forever — defense-in-depth for snapshot tests so accidental `.task` / `.onAppear` / `.onLoad` work can't mutate state mid-render (§13.2.1). One per protocol: `InertHealthKitService`, `InertNotificationsService`, `InertSubscriptionService`, `InertHydrationRepository`, `InertAnalyticsService`. |
| `Unimplemented<Service>` for every `AppDependencies` protocol and `Analytics.AnalyticsService` | Every method calls `Issue.record(_:)` to fail the active test. Use as a `withDependencies:` override when a code path should NOT touch a particular dependency (§10.5). One per protocol: `UnimplementedHealthKitService`, `UnimplementedNotificationsService`, `UnimplementedSubscriptionService`, `UnimplementedSpeciesRepository`, `UnimplementedHydrationRepository`, `UnimplementedAnalyticsService`. |
| `RecordingAnalyticsProvider` | An `actor` that captures every `AnalyticsCommand` it handles, in arrival order. Wrap in a real `AnalyticsServiceImpl(providers: [recorder])` to assert exactly which events a feature emits — see §10.6 for the test pattern. |

**Rules:**

- **Test targets `import AppTesting`** alongside their `@testable import <Feature>`. The shared types resolve at the module level — no per-test redeclaration.
- **Feature-specific stubs stay in their feature's test file.** `StubHealthKitService` (a scripted `Result<Bool, StubError>`) and `StubHydrationRepository` (with load/add/delete outcomes) are tied to a specific test's scenario and shouldn't be hoisted. `AppTesting` covers only the patterns that are duplicated verbatim across multiple targets.
- **When you add a new `*Service` or `*Repository` protocol to `AppDependencies` (or any new dependency in `Analytics`),** add an `Inert<Name>` and an `Unimplemented<Name>` to `AppTesting` in the same PR. Keeps the test boilerplate consistent and prevents the "everyone re-rolls their own" problem from re-appearing.
- **Don't add `.testValue` defaults to the dependency's `DependencyKey`** when a hand-rolled `AppTesting` stub already covers the use case — pick one source of truth.

## 17. Code comments and doc strings

**Don't reference Markdown files from inside Swift code, comments, or doc strings.** No `// per FEATURES.md §3.7.1`, no `/// (see STACK.md §4)`, no `// TCA.md §10.5`.

The Markdown files (FEATURES.md, STACK.md, this file) are living planning documents — sections are renumbered as the spec evolves, files are renamed, and entire docs may eventually be deleted or merged. A code comment that points at `STACK.md §3.4` becomes a lie the moment that section moves to §3.5, and silently rots from there. The reader follows the citation, finds something unrelated or nothing at all, and trusts the code less.

**Apply this rule to:**
- Source files in `Sources/**/*.swift`
- Test files in `Tests/**/*.swift`
- `xcconfig`, `entitlements`, JSON catalogs, and any other repo-checked-in artifact a future contributor might read

**What to do instead:**
- **Inline the *why* in plain prose.** If a comment needs to say *why* a line exists, write the reason directly. `// 250 mL — one cup; canonical sample because HealthKit's dietaryWater requires a quantity (Pixfin's domain is count-based)` beats `// per FEATURES.md §3.7.1`.
- **Cite the code, not the doc.** `// matches HealthKitServiceImpl.requestAuthorization` is durable; a section number is not.
- **For long-form rationale, link a commit or PR.** Git history doesn't get renumbered. A comment can reference a specific commit hash or PR URL when the full story matters and inlining would bloat the file.

**Where Markdown citations *are* fine:** other Markdown files. STACK.md can cross-reference FEATURES.md; this file can reference both. Markdown is the planning layer — internal links between planning docs are expected. The rule is about *Swift* and *config* artifacts treating Markdown as load-bearing.

If you find an existing Markdown citation in code, delete it or replace it with the actual rationale on your next pass through that file. Don't add new ones.

---

## 18. Maintenance

This guide is the source of truth for TCA conventions in Pixfin. Update it whenever a convention changes — don't let the codebase drift from this document, or vice versa.
