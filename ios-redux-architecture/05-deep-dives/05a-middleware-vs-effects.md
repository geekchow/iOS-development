# 5.5b — Sidebar: Why Middleware, Not Effects?

> **Where you are:** a sidebar to [5.5 Middleware](05-middleware.md).
> **What you'll know after this file:** the two ways to keep side effects out of a pure reducer (middleware *around* the reducer, or effects *returned from* it), how ShopList looks rewritten with effects, why this series uses middleware, and which one to choose for a real app.
>
> 中文版：[05.5b · 番外：为什么用 Middleware，而不是 Effect？](../zh/05-deep-dives/05a-middleware-vs-effects.md)

## The short answer

Both approaches solve the same problem: **reducers must be pure, but apps must do I/O.** They put the I/O in different places.

| | Middleware (classic Redux, ReSwift, this series) | Effects (Elm, TCA (The Composable Architecture), redux-loop) |
|---|---|---|
| Where the I/O lives | In functions **wrapped around** `dispatch`, separate from the reducer | In a value the **reducer returns** next to the new state |
| Reducer signature | `(State, Action) -> State` | `(inout State, Action) -> Effect<Action>` |
| Who decides "this action triggers that request"? | The middleware, by watching actions go by | The reducer case for that action, in the same `switch` |

This series uses middleware for three reasons:

1. **It follows the source.** The Accenture article, like Redux in JavaScript (JS) and ReSwift on iOS, uses the classic `(State, Action) -> State` reducer with middleware around it. The series set out to build that design.
2. **It keeps the core smallest.** A reducer that only returns state is the easiest thing to learn first. Effects add a second return value and a dependency-injection question on day one.
3. **Middleware is the natural home for cross-cutting work**, such as logging, analytics, and crash breadcrumbs: things that want to see *every* action without any reducer knowing about them.

Your question still matters, though. For **feature logic** like "load the list", effects are often the better design, and modern Swift architectures (TCA in particular) have moved that way. The rest of this sidebar shows why.

## Where the two ideas come from

*How did the two styles evolve?*

```mermaid
flowchart LR
  Elm["Elm architecture<br/>update returns<br/>(Model, Cmd Msg)"] --> Loop["redux-loop (JS)<br/>reducer returns<br/>[state, effect]"]
  Elm --> TCA["TCA (Swift, 2020)<br/>reducer returns<br/>an Effect"]
  Redux["Redux (2015)<br/>pure reducer<br/>+ middleware"] --> Thunk["redux-thunk, redux-saga,<br/>redux-observable"]
  Redux --> ReSwift["ReSwift (Swift)<br/>reducer + middleware"]
  Redux -. "kept effects<br/>out of reducers" .-> Loop
```

Elm had effects-as-return-values first. Redux deliberately left effects out of the core and gave them an extension point (middleware) instead, which led to a family of middleware libraries. TCA brought the Elm idea back to Swift.

## The key idea: an effect is a *description*, not an action taken

If a reducer *calls* `service.fetchItems()`, it isn't pure. If it *returns a value that describes* "call `fetchItems()` and send me the result", it still is: same input, same output, and nothing has happened yet. The **store** runs the description after the reducer returns.

```swift
/// A description of async work that may send actions back.
/// Returning one runs nothing; the store runs it after the reducer returns.
public struct Effect<Action> {
    public let run: (_ send: @escaping @MainActor (Action) -> Void) async -> Void

    public static var none: Effect { Effect { _ in } }

    public static func run(
        _ work: @escaping (_ send: @escaping @MainActor (Action) -> Void) async -> Void
    ) -> Effect {
        Effect(run: work)
    }
}

/// Changes state in place AND returns the effect to run next.
public typealias EffectReducer<State, Action> = (inout State, Action) -> Effect<Action>
```

The store becomes simpler than ReduxKit's, because there's no chain to build:

```swift
@MainActor
public final class EffectStore<State, Action>: ObservableObject {
    @Published public private(set) var state: State
    private let reducer: EffectReducer<State, Action>

    public init(initialState: State, reducer: @escaping EffectReducer<State, Action>) {
        self.state = initialState
        self.reducer = reducer
    }

    public func send(_ action: Action) {
        let effect = reducer(&state, action)            // 1. pure: new state + description
        Task { [weak self] in                           // 2. the store runs the effect
            await effect.run { action in self?.send(action) }
        }
    }
}
```

## ShopList rewritten with effects

The two middleware that did feature work, `apiMiddleware` and `persistenceMiddleware`, become cases in one reducer. The pure state rules (`appReducer` from [5.3](03-reducers.md)) are reused unchanged.

```swift
public struct ShopListEnvironment {          // dependencies, injected
    public var service: ShopListService
}

public func shopListReducer(_ env: ShopListEnvironment) -> EffectReducer<AppState, AppAction> {
    return { state, action in
        let before = state.list.items
        state = appReducer(state, action)               // the pure state rules

        switch action {
        case .loadItems:                                // was apiMiddleware
            return .run { send in
                do {
                    await send(.loadSucceeded(try await env.service.fetchItems()))
                } catch {
                    await send(.loadFailed(error.localizedDescription))
                }
            }

        case .addItem, .toggleItem, .deleteItem, .clearBought:   // was persistenceMiddleware
            let items = state.list.items
            guard items != before else { return .none }
            return .run { _ in try? await env.service.save(items) }

        case .setFilter, .loadSucceeded, .loadFailed:
            return .none
        }
    }
}
```

`loggingMiddleware` doesn't fit as a case, because it cares about *every* action. With effects it becomes a **higher-order reducer**, a function that wraps another reducer:

```swift
public func logging<State, Action>(
    _ reducer: @escaping EffectReducer<State, Action>,
    log: @escaping (String) -> Void = { print($0) }
) -> EffectReducer<State, Action> {
    return { state, action in
        log("→ \(action)")
        let effect = reducer(&state, action)
        log("  = \(state)")
        return effect
    }
}

let store = EffectStore(
    initialState: AppState(),
    reducer: logging(shopListReducer(ShopListEnvironment(service: FakeShopListService())))
)
```

That's middleware again in another form. Cross-cutting concerns want to *wrap*, whatever the architecture.

> All the code above was compiled and tested against the sample's `ShopListCore` (Swift 6.2): one test runs the effect by hand, and one runs it through the store.

## The same `.loadItems`, side by side

*Where does the "load" logic live in each style?*

```mermaid
sequenceDiagram
  participant V as View
  participant MW as apiMiddleware
  participant R as Reducer
  participant ES as EffectStore
  participant ER as Effect reducer
  Note over V,R: Middleware style: logic in two places
  V->>MW: dispatch(.loadItems)
  MW->>R: next(.loadItems)
  R-->>MW: isLoading = true
  MW->>MW: watches for .loadItems,<br/>starts Task
  Note over V,ER: Effect style: logic in one case
  V->>ES: send(.loadItems)
  ES->>ER: reducer(&state, .loadItems)
  ER-->>ES: isLoading = true<br/>+ Effect.run { fetch }
  ES->>ES: runs the returned effect
```

With middleware, to learn what `.loadItems` does you read `listReducer` (state) **and** search every middleware for `.loadItems` (I/O). With effects, one `case .loadItems:` tells the whole story.

## Comparison in detail

| Concern | Middleware | Effects |
|---|---|---|
| **Locality** | State change in the reducer, I/O in a middleware file: the logic for one action is split | State change and I/O in the same `case`, so nothing to hunt for |
| **Explicitness** | Any middleware can react to any action, invisibly. Add a middleware and old actions gain new behaviour | The reducer's return value lists everything that will happen |
| **Swallowing / rewriting actions** | Possible (`return` without `next`); powerful, but hidden control flow | Not possible: every action reaches the reducer |
| **Order sensitivity** | The order of `[logging, api, persistence]` matters ([5.5](05-middleware.md)) | No chain, no order to get wrong |
| **Testing** | Build a store with stub services, dispatch, wait for state ([5.8](08-testing.md)) | Call the reducer: assert the state synchronously, then run the returned effect by hand and assert the actions it sends. No store needed |
| **Cancellation** | Ad hoc: keep `Task` handles inside a middleware | Natural place for it: effects can carry IDs (TCA: `.cancellable(id:)`, `.cancel(id:)`) |
| **Composition** | Middleware is global, so features can't scope it | Effects map with the reducer: a child feature's `Effect<ChildAction>` is mapped to `Effect<AppAction>` by `pullback`/`Scope` |
| **Dependencies** | Captured when the middleware is created | Passed to the reducer (an *environment*, or TCA's `@Dependency`) |
| **Cross-cutting concerns** (logging, analytics) | ✅ Natural fit | Wrap with higher-order reducers; works, but it's the middleware idea again |
| **Learning curve** | Lowest: reducer stays `(S, A) -> S` | Higher: `inout`, the `Effect` type, environments |
| **Library code** | ~120 lines (ReduxKit) | Comparable for a basic version; production-grade (cancellation, testing, scoping) is what TCA provides |

## How each style tests `.loadItems`

**Middleware** needs a store, the real chain, and an expectation, because the I/O only happens inside `dispatch`:

```swift
let store = makeShopListStore(service: StubService(result: .success(items)), log: { _ in })
let done = expectation(description: "loaded")
let sub = store.subscribe { if !$0.list.items.isEmpty { done.fulfill() } }
store.dispatch(.loadItems)
await fulfillment(of: [done], timeout: 1)
```

**Effects** split the test into a pure part and an async part, with no store:

```swift
var state = AppState()
let effect = reducer(&state, .loadItems)
XCTAssertTrue(state.list.isLoading)             // pure part, synchronous

var sent: [AppAction] = []
await effect.run { sent.append($0) }           // async part, run by hand
XCTAssertEqual(sent, [.loadSucceeded(bread)])
```

TCA's `TestStore` takes this further: it fails the test if an effect sends an action you didn't assert on, or is still running when the test ends.

## So which should you use?

*Middleware or effects for this kind of work?*

```mermaid
flowchart TD
  Q1{"Does the side effect<br/>belong to one feature's<br/>action?"} -- "Yes (load, save,<br/>submit, search)" --> E["Effect returned<br/>by that reducer case"]
  Q1 -- "No, it applies to<br/>every action" --> M["Middleware or a<br/>higher-order reducer<br/>(logging, analytics)"]
  E --> Q2{"Many features,<br/>cancellation,<br/>exhaustive tests?"}
  Q2 -- Yes --> TCA["Adopt TCA rather<br/>than building it"]
  Q2 -- No --> Own["A small hand-built<br/>EffectStore is fine"]
```

My recommendation:

- **Learning Redux, or a small app:** start with middleware, as this series does. You see the store's mechanics clearly, and there are fewer types.
- **A growing app with real feature logic:** move feature I/O into effects, and keep middleware (or a wrapping reducer) for logging and analytics only. Most mature Redux-style codebases end up with this hybrid.
- **A large SwiftUI app:** use TCA, which is the effects model with cancellation, dependency injection, scoping, and `TestStore` already built and maintained.

The two aren't rivals so much as two answers to "where should I put the I/O?", each suited to a different kind of I/O. Middleware suits work that cuts across every action. Effects suit work that belongs to one action.

---
← [5.5a — Sidebar: Swift middleware through a TypeScript lens](05a-middleware-typescript-analogy.md) · Next → [5.6 — Connecting UIKit](06-connecting-uikit.md) · [Concept map](../03-concept-map.md)
