# Part 3 — The Concept Map

> **Where you are:** Stage 3, the whole territory at shallow depth.
> **What you'll know after this file:** the seven building blocks in dependency order, what each one *owns / knows / must not do*, and the full flow of one action in one diagram.

## 3.1 Domain mapping: from problem to concepts

| # | Problem element | Redux concept | One-line definition | ShopList type |
|---|---|---|---|---|
| 1 | "Everything the app knows right now" | **State** | One value that describes the whole app | `AppState` (with `ListState`, `Filter`) |
| 2 | "Something happened" | **Action** | A plain value that describes an event or intent | `AppAction` enum |
| 3 | "How the data changes because of that" | **Reducer** | Pure function `(State, Action) -> State` | `appReducer`, `listReducer`, `filterReducer` |
| 4 | "Where the data lives and who may change it" | **Store** | Holds the state, runs `dispatch`, notifies subscribers | `Store<AppState, AppAction>` |
| 5 | "Talking to the outside world" | **Middleware** | Function that wraps `dispatch` to add side effects | `loggingMiddleware`, `apiMiddleware`, `persistenceMiddleware` |
| 6 | "A screen that shows the data" | **Subscriber** | A closure called with every new state | `ShopListViewController.render(_:)`, `SummaryView` |
| 7 | "A value calculated from the data" | **Selector** | Function or computed property that derives data from state | `visibleItems`, `remainingCount`, `progress` |

Each concept depends only on those above it: actions are meaningless without state, a reducer needs both, the store needs the reducer, and so on.

## 3.2 Key players: owns / knows / must not

| Player | Owns | Knows about | Must **not** |
|---|---|---|---|
| **State** | All app data | Nothing (plain value) | Hold references to views, services, or closures |
| **Action** | The details of one event (an ID, a name, a result) | Nothing | Contain logic |
| **Reducer** | The rules for each transition | State, Action | Do I/O, read the clock, create UUIDs, or dispatch |
| **Store** | The only mutable copy of state; the subscriber list | Reducer, middleware chain | Contain business rules |
| **Middleware** | Side effects | `getState`, `dispatch`, `next` | Mutate state directly |
| **View (subscriber)** | Its own UI widgets | The store (to read and dispatch) | Keep its own copy of app data, or mutate state |
| **Selector** | Nothing | State | Have side effects or store results in state |

## 3.3 The whole flow

*What happens, in order, when a view dispatches one action?*

```mermaid
sequenceDiagram
  participant V as View (UIKit / SwiftUI)
  participant S as Store
  participant L as loggingMiddleware
  participant A as apiMiddleware
  participant R as appReducer
  participant Svc as ShopListService

  V->>S: dispatch(.loadItems)
  S->>L: action
  L->>A: next(.loadItems)
  A->>R: next(.loadItems)
  R-->>S: new state (isLoading = true)
  S-->>V: notify subscribers → render spinner
  A->>Svc: Task { fetchItems() }
  Note over A,Svc: time passes (await)
  Svc-->>A: [Milk, Eggs, Coffee beans]
  A->>S: dispatch(.loadSucceeded(items))
  S->>L: action (whole chain again)
  L->>A: next
  A->>R: next
  R-->>S: new state (items, isLoading = false)
  S-->>V: notify → render table
```

Two things to notice:

1. **The async result re-enters at the top.** `apiMiddleware` doesn't change state itself; it dispatches a new action, which goes through logging and the reducer like any other.
2. **The view only ever sees complete states.** It renders `isLoading = true`, later the full list, and never anything in between.

## 3.4 What lives where in the sample

*How are the files split between the package and the app?*

```mermaid
flowchart TB
  subgraph Pkg["ReduxKit package (macOS + iOS, testable)"]
    direction TB
    RK["ReduxKit<br/>Store, Reducer, Middleware,<br/>Subscription, combineReducers,<br/>select, binding"]
    Core["ShopListCore<br/>AppState, AppAction, reducers,<br/>middleware, selectors, service"]
    T["Tests (15)"]
    Core --> RK
    T --> Core
  end
  subgraph App["ShopList app (iOS)"]
    SD["SceneDelegate<br/>creates the one store"]
    VC["ShopListViewController<br/>(UIKit)"]
    SV["SummaryView<br/>(SwiftUI)"]
    SD --> VC
    SD --> SV
  end
  App --> Pkg
```

The domain logic has **no UIKit or SwiftUI imports**, so all of it builds and tests with `swift test` on a Mac. Only rendering lives in the app target.

---
← [02 — What](02-what.md) · Next → [04 — Running example](04-running-example.md)
