# Pixfin — TCA Feature Authoring Guide

> The patterns in this guide are extracted from the **RJTech.iOS.PhotoCRM** codebase, which has run them in production through ~20 features. They are not inventions — they are conventions to follow verbatim unless you have a specific reason not to. Pair this with [STACK.md](STACK.md) §4 (per-feature SPM targets) and §12 (naming conventions).

---

## 1. The five rules

Every feature in Pixfin must obey these. The rest of the document explains how.

1. **Every stored property in `State` is `fileprivate`.** No exceptions for "convenience." The view reads the store; siblings don't reach into your state.
2. **A parent never writes to child state directly.** It calls a `mutating` reduce method the child exposes, or it presents/dismisses the child via `@Presents`.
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
        fileprivate let entryDate: Date

        // 2. Loaded data — var
        fileprivate var todaysEntries: [HydrationEntry]
        fileprivate var isLoading: Bool

        // 3. Editable form fields — var
        fileprivate var draftAmountML: Int
        fileprivate var isAmountValid: Bool

        // 4. Presented children — @Presents var
        @Presents fileprivate var paywall: PaywallFeature.State?

        // 5. Inline alerts — embedded reducers
        fileprivate var errorAlert = ErrorAlert.State()

        // 6. Derived/computed
        fileprivate var canSave: Bool { isAmountValid && draftAmountML > 0 }

        // 7. The init is the public surface
        init(entryDate: Date = Date()) {
            self.entryDate = entryDate
            self.todaysEntries = []
            self.isLoading = false
            self.draftAmountML = 0
            self.isAmountValid = true
        }

        // 8. Validation lives on State, called from the reducer
        fileprivate mutating func validate() {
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
                return .run { [amount = state.draftAmountML, date = state.entryDate] send in
                    await send(.saveComplete(
                        Result { try await hydrationRepository.add(amountML: amount, on: date) }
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

The view goes immediately below the reducer in the same file. Keep it `internal` (or `public` for parents to mount it — see §10).

---

## 3. State: `fileprivate` is the rule

> **Every stored property in `State` is `fileprivate`.** This is the single most-violated TCA convention in the wild, and it is the most important to keep.

Why:
- Sibling features cannot reach into your state — the compiler stops them.
- The view reads via the store (which has access because it is in the same file).
- Refactoring property names doesn't ripple across the package.
- All mutation goes through `Action` cases or through explicit `mutating` methods on `State` that you publish on purpose.

PhotoCRM example — every property in `SessionFeature.State` is fileprivate, including the loaded `session: Session?` and the editable form fields ([SessionFeature.swift:18-50](https://example/path)):

```swift
@ObservableState
struct State: Hashable {
    fileprivate let sessionId: UUID
    fileprivate var session: Session?
    fileprivate var mode: ScreenMode
    fileprivate var isPaid: Bool
    // ...
    fileprivate var title: String
    fileprivate var date: Date
    @Presents fileprivate var invoiceFeature: InvoiceNavigationStackFeature.State?
}
```

**The only public surface on `State` is:**
- `init(...)` — used by the parent to construct child state
- Hand-picked `mutating` methods (see §4) — used by the parent to apply small edits to the child without going through an action round-trip
- Hand-picked `func` methods that return `Effect<Action>` (see §4) — used by the parent to ask the child to do work

If a property *must* be readable from outside the file (e.g. for a snapshot test assertion), expose it as a computed `var` in an explicit extension and document that it is read-only API.

---

## 4. Parent → child mutation: `mutating` reduce methods, not direct writes

When a parent needs to push a value into already-presented child state — for example, a navigation pop returning an `Address` to a `SessionFeature` form — the parent **does not** write to `state.path[id:].sessionDetails.location = address`. That field is `fileprivate`; the compiler blocks you, and that is correct.

Instead, the child publishes a small `mutating func reduce(...)` on `State` for the specific edit the parent is allowed to make:

```swift
@ObservableState
struct State: Hashable {
    fileprivate var location: Address?
    // ...

    mutating func reduce(address: Address?) {
        self.location = address
    }
}
```

The parent calls it from its own reducer:

```swift
// In SessionListNavigationStackFeature
case .path(.element(let id, action: .address(.delegate(.saved(let address))))):
    state.path.pop(from: id)
    guard let lastId = state.path.ids.last else { return .none }
    state.path[id: lastId, case: \.sessionDetails]?.reduce(address: address)
    return .none
```

Same shape for "ask the child to fetch":

```swift
@ObservableState
struct State: Hashable {
    // ...
    func fetch() -> Effect<SessionListFeature.Action> {
        .merge(.send(.loadSummary), .send(.fetch))
    }
    func refreshEntitlement() -> Effect<SessionListFeature.Action> {
        .send(.refreshEntitlement)
    }
}
```

Parent invocation:

```swift
case .invoices(.path(.element(_, action: .invoiceDetails(.delegate(.saved))))):
    state.sessions.path = .init()
    return state.sessions.sessions.fetch().map { .sessions(.sessions($0)) }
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
// In SessionListFeature, after presenting the paywall
.ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }

// In the reduce body
case .paywall(.presented(.delegate(.subscribed))):
    state.paywall = nil
    state.selectClient = .init()
    return .merge(.send(.refreshEntitlement), .send(.loadHasCreatedSession))
```

**Naming `Delegate` cases — non-negotiable rules:**
- **Past-tense or noun phrases that name an event.** ✅ `saved(Entry)`, `deleted`, `subscribed`, `paidUpdated`. ❌ `closeAndRefreshList`, `tellParentToOpenInvoice`.
- **Speak the child's vocabulary, not the parent's.** The child does not know which parent presents it; multiple parents may. `PaywallFeature.Delegate.subscribed` works for `SessionListFeature` and for `SettingsFeature` alike.
- **Carry just enough payload to be useful.** Pass the saved entity if downstream consumers will use it; pass nothing if a re-fetch is cheaper than a stale snapshot.
- **`Delegate: Equatable`**, never `Sendable`-only. Equatability lets `TestStore.receive(\.delegate.saved)` work cleanly.

**Side rule — the `@Presents` dismiss-after-delegate dance.** When the parent reacts to a delegate, it usually also needs to dismiss the child. PhotoCRM does this explicitly and synchronously by setting the optional to `nil`:

```swift
case .paywall(.presented(.delegate(.subscribed))):
    state.paywall = nil          // ← dismiss
    state.selectClient = .init()  // ← present next
    return .merge(...)
```

Don't rely on the child to dismiss itself by sending `.delegate(.dismissed)` and hoping the parent gets there. Some flows (like AddressFeature's deleted case) emit `.delegate(.deleted)` and the parent both pops and applies the change in one place ([SessionListNavigationStackFeature.swift:45-49](https://example/path)).

---

## 6. The `*NavigationStackFeature` pattern

A list-detail flow always lives in three features:
- `<Name>ListFeature` — the root screen of the stack (e.g. `SessionListFeature`)
- `<Name>Feature` — a detail or editor screen pushed onto the stack (e.g. `SessionFeature`)
- `<Name>ListNavigationStackFeature` — owns the `StackState` + `Path` enum, scopes to the root feature, and is the **only** place that intercepts delegate actions from pushed children

```swift
@Reducer
struct SessionListNavigationStackFeature {

    @Reducer
    enum Path {
        case sessionDetails(SessionFeature)
        case filteredSessions(FilteredSessionsFeature)
        case address(AddressFeature)
    }

    @ObservableState
    struct State: Hashable {
        var path = StackState<Path.State>()
        var sessions = SessionListFeature.State()
    }

    enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case sessions(SessionListFeature.Action)
    }

    var body: some ReducerOf<Self> {
        Scope(state: \.sessions, action: \.sessions, child: SessionListFeature.init)
        Reduce { state, action in
            switch action {

            // Address pushed deep in the stack saved → pop, push value into previous screen
            case .path(.element(let id, action: .address(.delegate(.saved(let address))))):
                state.path.pop(from: id)
                guard let lastId = state.path.ids.last else { return .none }
                state.path[id: lastId, case: \.sessionDetails]?.reduce(address: address)
                return .none

            case .path(.element(let id, action: .address(.delegate(.deleted)))):
                state.path.pop(from: id)
                guard let lastId = state.path.ids.last else { return .none }
                state.path[id: lastId, case: \.sessionDetails]?.reduce(address: nil)
                return .none

            // Detail screen deleted → pop + refresh root list
            case .path(.element(let id, action: .sessionDetails(.delegate(.deleted)))):
                state.path.pop(from: id)
                return state.sessions.fetch().map(Action.sessions)

            // Detail screen edited paid status → refresh root list (no pop)
            case .path(.element(_, action: .sessionDetails(.delegate(.paidUpdated)))):
                return state.sessions.fetch().map(Action.sessions)

            default:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
    }
}

extension SessionListNavigationStackFeature.Path.State: Hashable {}
```

**Five rules for navigation-stack features:**

1. **`Path` is a `@Reducer enum`.** Each case is `case <name>(<Feature>)`. The compiler synthesises `Path.State` and `Path.Action`.
2. **State holds `var path = StackState<Path.State>()` plus the root feature's state.** Both are non-`fileprivate` because the SwiftUI `NavigationStack(path:)` binding needs them. The root feature's State is still `fileprivate` *inside its own file* — what's `var` here is the wrapper at the navigation level.
3. **Three kinds of delegate handlers, in order:**
   - **Pop + apply value:** child saved/deleted, parent pops it and pushes the value into the previous screen via that screen's `mutating reduce(...)`.
   - **Pop + refresh root:** terminal action (e.g. `deleted`) that invalidates the list — pop and call `state.sessions.fetch()`.
   - **No-pop + refresh root:** child stayed visible but root's data changed (e.g. `paidUpdated` from inside detail) — just call `fetch()`.
4. **Do not put business logic in the navigation feature.** Its only job is wiring delegate edges. If the body grows beyond ~50 lines of switch cases, you're solving the wrong problem in the wrong place.
5. **The NavigationView wrapper is a sibling struct in the same file**, not buried elsewhere:

```swift
struct SessionListNavigationStack: View {

    @Bindable var store: StoreOf<SessionListNavigationStackFeature>

    var body: some View {
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            SessionListView(store: store.scope(state: \.sessions, action: \.sessions))
        } destination: { store in
            switch store.case {
            case .sessionDetails(let store): SessionView(store: store)
            case .filteredSessions(let store): FilteredSessionsView(store: store)
            case .address(let store): AddressView(store: store)
            }
        }
    }
}
```

**Cross-tab coordination** lives one level up, in `AppFeature`. PhotoCRM does this when a session marked paid in the Sessions tab needs to invalidate the Invoices tab:

```swift
// In AppFeature.body
case .sessions(.path(.element(_, action: .sessionDetails(.delegate(.paidUpdated))))):
    state.invoices.path = .init()
    return state.invoices.invoices.fetch().map { .invoices(.invoices($0)) }
```

`AppFeature` reaches into its child navigation features the same way: clear the path, then call the root feature's `fetch()` mutating-reduce-style helper.

---

## 7. The `RootFeature` pattern (auth gating, not tabs)

Above `AppFeature` sits a `RootFeature` whose only job is to decide which screen the app is showing right now: `loading`, `onboarding`, `login`, or `main`. State is an enum, not a struct:

```swift
@Reducer
struct RootFeature {

    @Shared(.appStorage("hasSeenOnboarding")) var hasSeenOnboarding: Bool = false

    @ObservableState
    enum State: Hashable {
        case loading
        case onboarding(OnboardingFeature.State)
        case login(LoginFeature.State)
        case main(AppFeature.State)

        init() { self = .loading }
    }

    enum Action: Sendable {
        case onboarding(OnboardingFeature.Action)
        case login(LoginFeature.Action)
        case main(AppFeature.Action)
        case checkAuth
        case checkAuthComplete(Result<User?, Error>)
        case userDidLogin(User)
        case userDidLogout
    }

    @Dependency(\.userRepository) var userRepository

    var body: some Reducer<State, Action> {
        Reduce { state, action in
            switch action {
            case .checkAuth:
                state = .loading
                return .run { send in
                    await send(.checkAuthComplete(
                        Result { try await userRepository.user() }
                    ))
                }

            case .checkAuthComplete(.success(let user)):
                if user != nil { state = .main(.init()) }
                else if !hasSeenOnboarding { state = .onboarding(.init()) }
                else { state = .login(.init()) }
                return .none

            case .onboarding(.delegate(.completed)):
                $hasSeenOnboarding.withLock { $0 = true }
                state = .login(.init())
                return .none

            // ...
            default: return .none
            }
        }
        .ifCaseLet(\.onboarding, action: \.onboarding) { OnboardingFeature() }
        .ifCaseLet(\.login,      action: \.login)      { LoginFeature() }
        .ifCaseLet(\.main,       action: \.main)       { AppFeature() }
    }
}
```

**For Pixfin** there is no login (per FEATURES.md §8 — no auth in v1), so the enum is leaner:

```swift
enum State: Hashable {
    case loading
    case onboarding(OnboardingFeature.State)
    case main(AppFeature.State)
}
```

`RootFeature` decides `loading → onboarding (if !hasSeenOnboarding) → main`. `AppFeature` owns the 3-tab `TabView` (or `NavigationSplitView` on iPad) per FEATURES.md §3.0.

---

## 8. The `EntryPoint.swift` boundary

Each Apple-required Xcode target (`App/`, `Widget/`, `Watch/`) holds exactly one `EntryPoint.swift` with the `@main` attribute and nothing else. PhotoCRM's example:

```swift
import ComposableArchitecture
import FirebaseCore
import SwiftUI

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: ...) -> Bool {
        FirebaseApp.configure()
        return true
    }
}

@main
struct EntryPoint: App {
    @Environment(\.colorScheme) var colorScheme
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            RootView(store: .init(initialState: .init(), reducer: { RootFeature() }))
                .preferredColorScheme(.light)
        }
    }
}
```

For Pixfin, the equivalent is identical except: no Firebase (replace with Sentry + TelemetryDeck init), and no `.preferredColorScheme(.light)` (Pixfin honors system Appearance — STACK.md §3.4).

The entry point owns the global store. Everything below it is declared in package targets.

---

## 9. Dependencies — three layers, three names

Side effects are organised into three role-named layers. Each is a `@Dependency`-registered protocol. **Reducers never call `URLSession`, `HKHealthStore`, `Transaction.currentEntitlements`, etc. directly** — they always go through one of these.

| Layer | Suffix | Owns | Imports |
|---|---|---|---|
| **Repository** | `*Repository` | A single domain entity's CRUD: `entries(on:)`, `add(amountML:)`, `delete(id:)` | `Models` only |
| **Mapper** | `*Mapper` | Pure translation between layers: `Response → Domain`, `Domain → Request` | `Models` only |
| **Service** | `*Service` | Cross-cutting orchestration of platform APIs (StoreKit, HealthKit, CloudKit, notifications) | `Models`, plus the relevant Apple framework |

### 9.1 Repository

```swift
import Dependencies
import Foundation

// MARK: - Interface
protocol HydrationRepository: Sendable {
    func entries(on date: Date) async throws -> [HydrationEntry]
    func add(amountML: Int, on date: Date) async throws -> HydrationEntry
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
- The `liveValue` is a singleton `.shared` (PhotoCRM uses `final class … @unchecked Sendable` because the in-memory mock holds mutable state; replace with `struct` once the backing store is real).
- Methods take **plain Swift types** (`Date`, `Int`, `UUID`), never `Response`/`Request` types — those are mapper concerns.

### 9.2 Mapper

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
- Pixel-art atlas metadata where the JSON catalog doesn't match the in-app `DecorItem`
- Skip it for trivial 1:1 mappings — premature mapping is just boilerplate

### 9.3 Service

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
| `CloudSyncClient` | CloudKit private DB |
| `HapticsClient` | `UINotificationFeedbackGenerator` |
| `AnalyticsClient` | TelemetryDeck SDK |

(STACK.md uses `*Client` for these; PhotoCRM's `*Service` is interchangeable. Pick one and apply consistently — this guide writes new ones as `*Client` to match STACK.md §2.4.)

### 9.4 Calling dependencies from a reducer

Inside the reducer, depend on the protocol and call it from `.run`:

```swift
@Dependency(\.hydrationRepository) var hydrationRepository
@Dependency(\.subscriptionService) var subscriptionService

case .save:
    state.isLoading = true
    return .run { [amount = state.draftAmountML, date = state.entryDate] send in
        await send(.saveComplete(
            Result { try await hydrationRepository.add(amountML: amount, on: date) }
        ))
    }
```

**Rules:**
- **Capture state values into the closure** with `[amount = state.draftAmountML]` — never reference `state` inside `.run` (Swift 6 strict concurrency forbids it anyway).
- **Wrap the throwing call in `Result { ... }`** and dispatch `.completion(.success/.failure(...))` — never let an effect silently swallow errors.
- **Live values default to mocks during development** and switch to real implementations near launch. PhotoCRM's `SubscriptionServiceKey.liveValue = MockSubscriptionService.shared` is intentional — change to `StoreKitSubscriptionService()` only when you're ready to test against StoreKit Sandbox.

### 9.5 Test overrides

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

---

## 10. SPM target visibility cheat sheet

Per STACK.md §4.1, every feature is its own SPM target. That makes Swift `internal`-by-default actually do work for you — but you have to mark the small public API surface explicitly:

| Symbol | Visibility |
|---|---|
| The `@Reducer` struct (`WaterLogFeature`) | `public` |
| `State` and `Action` types | `public` |
| `Delegate` enum | `public` |
| **Stored properties of `State`** | **`fileprivate`** (always) |
| `init(...)` on `State` | `public` |
| Hand-picked `mutating reduce(...)` methods | `public` |
| Hand-picked `func ... -> Effect<Action>` helpers | `public` |
| Action cases | `public` (enum cases follow the enum's visibility) |
| Reducer body | `public` |
| The SwiftUI `View` (`WaterLogView`) | `public` |
| Subviews, helpers, formatters | `internal` or `fileprivate` |

The `public init() {}` on the reducer struct is required so other targets can instantiate it. The `body` being `public` is required so other targets can compose with `Scope`, `ifLet`, `ifCaseLet`.

---

## 11. File layout per feature target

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

A repository / mapper / service that this feature owns goes in the same target if no other feature uses it; otherwise it lives in `Sources/Dependencies/`.

---

## 12. Checklist for a new feature

Before opening a PR:

- [ ] One `*Feature.swift` file with `@Reducer struct`, `@ObservableState struct State`, `enum Action: BindableAction, Sendable`, and `enum Delegate: Equatable` (if it has any cross-feature events).
- [ ] **Every stored property in `State` is `fileprivate`.**
- [ ] All side effects go through `@Dependency` — no inline `URLSession`, `HKHealthStore`, `Transaction.currentEntitlements`.
- [ ] The reducer never handles its own `delegate(...)` cases; only the parent does.
- [ ] If a parent needs to push a value into this feature's already-mounted state, you exposed a `mutating func reduce(...)` for it — not a public stored property.
- [ ] Errors flow through a `Result.failure → ErrorAlert` path; no silent failures.
- [ ] If the feature is a list-detail flow, you authored a `*NavigationStackFeature` to own the path and intercept child delegates.
- [ ] If the feature is presentable from anywhere (paywall, encyclopedia), it depends on **zero other feature targets**.
- [ ] Unit tests: every `Action` case that mutates state has a `TestStore.send` covering it; every effect has `TestStore.receive` for both success and failure.
- [ ] Snapshot tests in both light and dark, both iPhone and iPad size classes (per STACK.md §10).

---

## 13. Source

This guide encodes the patterns observed in **RJTech.iOS.PhotoCRM** as of 2026-04-25. When PhotoCRM's conventions evolve, update this document — don't let it drift from the reference codebase.
