# Part 2 — What Redux Is (and Isn't)

> **Where you are:** Stage 2, the definition and boundaries.
> **What you'll know after this file:** the one-sentence definition, the three principles, what Redux does *not* cover, and how it relates to MVC, MVVM, ReSwift, and TCA.

## 2.1 One-sentence definition

**Redux is a pattern in which the entire app state is a single value held by a single store, and the only way to change it is to dispatch an action that a pure reducer function turns into the next state.**

It's a *pattern*, not a framework. The whole library for ShopList is about 120 lines of code ([5.4](05-deep-dives/04-store.md)).

## 2.2 The three principles

| Principle | Meaning | In Swift |
|---|---|---|
| **Single source of truth** | All app state lives in one tree inside one store | `struct AppState`, one `Store<AppState, AppAction>` instance |
| **State is read-only** | You can't assign to the state; you can only describe a change with an action | `public private(set) var state`, and the only way in is `dispatch(_:)` |
| **Changes are made with pure functions** | `(State, Action) -> State`, with no side effects and the same output for the same input | `func appReducer(_ state: AppState, _ action: AppAction) -> AppState` |

Swift helps with all three: `struct` gives value semantics (copies can't change each other), `enum` with associated values describes actions exactly, and `private(set)` enforces read-only access.

## 2.3 Unidirectional Data Flow (UDF)

*Which way does data move?*

```mermaid
flowchart LR
  A["Action"] --> D["dispatch"] --> M["Middleware"] --> R["Reducer"] --> S["State"] --> V["View"] --> A
```

There's no arrow back from View to State. A view can't write `state.items.append(...)`; it can only send an action and wait for the new state to come back to it. This one-way loop is what makes every change traceable.

## 2.4 Scope: what Redux is *not*

| Redux is not… | Because… |
|---|---|
| A UI framework | It doesn't draw anything; UIKit or SwiftUI still render |
| A networking or persistence layer | It only gives side effects a place to live (middleware); you still write `URLSession` and file code |
| A replacement for local view state | A text field's cursor position or a scroll offset normally stays in the view (see [7.3](07-next-steps.md)) |
| A navigation system | You *can* put navigation in state, but Redux itself doesn't define how |
| Free | Every event becomes an action and a reducer case: more code for small apps |

## 2.5 Redux compared with what you know

| | MVC | MVVM | Redux |
|---|---|---|---|
| Who owns data? | Each VC (or a model it holds) | Each view model | **One store** |
| How does data change? | Direct mutation anywhere | View model methods | **`dispatch(action)` → reducer** |
| How do views update? | Manual reloads, delegates, notifications | Bindings (Combine, closures, `@Published`) | **Subscribe to the store; render the whole state** |
| Side effects | In the VC | In the view model or services | **Middleware** |
| Cross-screen sync | Your problem | Your problem | **Automatic: same state** |
| Unit of testing | Hard (needs UI) | View model | **Reducer (pure function)** and middleware |

Redux and MVVM can be combined: a view model can subscribe to the store and turn `AppState` into ready-to-display strings. The [Commencis article](https://medium.com/commencis/using-redux-with-mvvm-on-ios-18212454d676) shows that style. This series keeps views connected directly to the store so the Redux parts stay visible.

## 2.6 Hand-built vs. library

| Option | What you get | When to choose |
|---|---|---|
| **Hand-built store** (this series) | ~120 lines you fully understand; no dependency | Learning; small and medium apps; teams that want control |
| **[ReSwift](https://github.com/ReSwift/ReSwift)** | Mature Redux port: store, middleware, subscriptions with `select`, `skipRepeats` | Want classic Redux without writing it |
| **[TCA](https://github.com/pointfreeco/swift-composable-architecture)** | Redux-like core plus effects, dependency injection, navigation, and test tools, built around SwiftUI | Large SwiftUI apps; happy to adopt a framework |

Everything you learn by building the store yourself carries over to both libraries.

---
← [01 — Why](01-why.md) · Next → [03 — Concept map](03-concept-map.md)
