# 5.4 — The Store: Building It from Scratch

> **Where you are:** deep dive 4 of 8, the heart of the library. **Example steps:** 1, 2, 6.
> **What you'll know after this file:** every line of ReduxKit's `Store`: how `dispatch` works, how the middleware chain is assembled, how subscriptions are added and removed, and why the store is `@MainActor` and an `ObservableObject`.

## Why it exists
State, actions, and reducers are just types and functions. Something has to **hold** the current state, **run** the reducer when an action arrives, and **tell** the views. That's the store, and there's exactly one per app.

## Its public surface

```swift
@MainActor
public final class Store<State, Action>: ObservableObject {
    public private(set) var state: State                       // read-only from outside
    public init(initialState: State,
                reducer: @escaping Reducer<State, Action>,
                middleware: [Middleware<State, Action>] = [])
    public func dispatch(_ action: Action)                      // the only way in
    public func subscribe(_ onChange: @escaping (State) -> Void) -> Subscription
}
```

Four members. Everything else is private.

## The full implementation, annotated

```swift
@MainActor
public final class Store<State, Action>: ObservableObject {

    public private(set) var state: State

    private let reducer: Reducer<State, Action>
    private var dispatchFunction: Dispatch<Action>!
    private var subscribers: [UUID: (State) -> Void] = [:]
    private var isReducing = false

    public init(
        initialState: State,
        reducer: @escaping Reducer<State, Action>,
        middleware: [Middleware<State, Action>] = []
    ) {
        self.state = initialState
        self.reducer = reducer

        // ① The innermost step of the chain: run the reducer.
        let reduce: Dispatch<Action> = { [unowned self] action in
            self.reduce(action)
        }

        // ② Wrap it with each middleware, so that middleware[0] runs first:
        //    dispatch -> m0 -> m1 -> ... -> reduce
        self.dispatchFunction = middleware.reversed().reduce(reduce) { next, middleware in
            middleware(
                { [unowned self] in self.state },                  // getState
                { [unowned self] action in self.dispatch(action) } // dispatch (from the top)
            )(next)
        }
    }

    public func dispatch(_ action: Action) {
        dispatchFunction(action)                                   // ③
    }

    public func subscribe(_ onChange: @escaping (State) -> Void) -> Subscription {
        let id = UUID()
        subscribers[id] = onChange
        onChange(state)                                            // ④ render immediately
        return Subscription { [weak self] in
            self?.subscribers[id] = nil                            // ⑤ unsubscribe
        }
    }

    private func reduce(_ action: Action) {
        precondition(!isReducing, "Reducers must not dispatch actions.") // ⑥
        isReducing = true
        objectWillChange.send()                                    // ⑦ SwiftUI
        state = reducer(state, action)                             // ⑧ the only write
        isReducing = false
        for onChange in subscribers.values {                       // ⑨ UIKit & others
            onChange(state)
        }
    }
}
```

### ①–② Building the chain once
The middleware chain is built **once**, in `init`, by wrapping functions around each other. Given `[logging, api, persistence]`:

```
reduce                                         (start)
persistence(next: reduce)                      (wrap 1, last middleware first)
api(next: persistence(next: reduce))           (wrap 2)
logging(next: api(next: persistence(...)))     (wrap 3) → stored as dispatchFunction
```

`reversed()` is what makes `middleware[0]` the **outermost** layer, so it sees each action first and the final state last.

*What does `dispatchFunction` look like once assembled?*

```mermaid
flowchart LR
  D["dispatch(action)"] --> L["logging"]
  L -- next --> A["api"]
  A -- next --> P["persistence"]
  P -- next --> R["reduce()"]
  R --> S[("state")]
  R --> N["notify subscribers"]
  A -. "store.dispatch(newAction)<br/>(re-enters at the top)" .-> D
```

Each middleware receives two different "dispatch" functions, and the difference matters:
- **`next`** passes the action to the *rest* of the chain.
- **`dispatch`** starts a *new* action from the *top*, through every middleware again. That's how `apiMiddleware` delivers `.loadSucceeded`.

### ③ `dispatch` is just a call
No queue, no thread hop. The whole chain, reducer, and notification run synchronously before `dispatch` returns. When `store.dispatch(.toggleItem(id:))` returns in the VC, `store.state` is already updated.

### ④ Immediate first call
`subscribe` calls the closure right away with the current state. A view never has to render twice ("initial setup" and "on change"); it has one `render(state)`.

### ⑤ Subscriptions
`subscribe` returns a `Subscription` token. The subscriber keeps it in a property; when the VC is deallocated, the token is released and its `deinit` removes the closure:

```swift
@MainActor
public final class Subscription {
    private var onCancel: (@MainActor () -> Void)?
    init(onCancel: @escaping @MainActor () -> Void) { self.onCancel = onCancel }

    public func cancel() { onCancel?(); onCancel = nil }

    deinit {
        // deinit is not main-actor isolated, so hop back to the main actor.
        if let onCancel { Task { @MainActor in onCancel() } }
    }
}
```

This is the same pattern as Combine's `AnyCancellable`. Two `weak` references make it leak-free: the token holds the store weakly (`[weak self]` in ⑤), and the subscriber closure should hold the VC weakly (`[weak self] state in self?.render(state)`, see [5.6](06-connecting-uikit.md)).

### ⑥ No dispatch while reducing
If a reducer could dispatch, state would change in the middle of a change. The `precondition` makes that a crash instead of a mystery. (Subscribers are called *after* `isReducing` is reset, so the guard doesn't catch them. A subscriber that dispatches causes a nested update, as the failure table below describes.) Dispatching from **middleware** is fine and expected: by the time an async `Task` runs, the current reduce has finished.

### ⑦–⑨ One write, two notification paths
Line ⑧ is the **only** place in the whole app where state is assigned. Around it:
- `objectWillChange.send()` tells SwiftUI to re-evaluate any `body` that observes the store ([5.7](07-connecting-swiftui.md)).
- The subscriber loop calls every UIKit `render` ([5.6](06-connecting-uikit.md)).

## Why `@MainActor`?
The state is read by UI code, and UIKit and SwiftUI must be updated on the main thread. Marking the store `@MainActor` means:
- `dispatch` can only be called from the main actor; the compiler rejects a call from a background thread.
- Reducers and subscribers always run on the main thread, so a `render` can touch views directly.
- Async middleware hops back with `Task { @MainActor in dispatch(...) }`.

The cost: reducers must be fast. Anything slow belongs in middleware, off the main actor.

## Why `ObservableObject`?
It costs one line (`objectWillChange.send()`) and lets the same store be used with `@EnvironmentObject`/`@ObservedObject` in SwiftUI. On iOS 17+ you could use the `@Observable` macro instead ([5.7](07-connecting-swiftui.md)).

## Composition root
The app assembles its store in one function, shared with the tests:

```swift
@MainActor
public func makeShopListStore(service: ShopListService, initialState: AppState = AppState(),
                              log: @escaping (String) -> Void = { print($0) })
    -> Store<AppState, AppAction> {
    Store(initialState: initialState, reducer: appReducer, middleware: [
        loggingMiddleware(log: log),
        apiMiddleware(service: service),
        persistenceMiddleware(service: service),
    ])
}

// SceneDelegate
private let store = makeShopListStore(service: FakeShopListService())
```

The store is created **once** and **passed in** (initialiser injection for UIKit, environment for SwiftUI). Don't make it a global singleton; injecting it keeps previews and tests able to use their own store.

## ⚓ Back to the example
- **Step 1.** `makeShopListStore` builds `logging → api → persistence → reduce`.
- **Step 2.** The VC's `subscribe` runs `render` immediately with the empty state; the subscriber count is 1.
- **Step 6.** `dispatch(.toggleItem)` → chain → ⑧ writes the new state → ⑦ SwiftUI Summary invalidates → ⑨ UIKit List renders. All of this happens before `dispatch` returns.

## Failure behaviour
| Mistake | Effect |
|---|---|
| Not keeping the `Subscription` (`_ = store.subscribe…`) | Token is released at once; the view renders once and never updates |
| Strong `self` in the subscribe closure | Store → closure → VC: the VC never deallocates |
| Two stores | Two sources of truth again (P1) |
| Calling `dispatch` from a background queue | Compile error under `@MainActor` (good); without it, data races |
| Dispatching from a subscriber synchronously | Nested update inside the notification loop: other subscribers get called twice and out of order, and a subscriber that dispatches on every change loops forever. Dispatch from user events or middleware instead |

---
← [5.3 — Reducers](03-reducers.md) · Next → [5.5 — Middleware](05-middleware.md) · [Concept map](../03-concept-map.md)
