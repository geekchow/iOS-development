# 5.5 — Middleware: Side Effects and Async

> **Where you are:** deep dive 5 of 8. **Example steps:** 1, 3, 4, 5, 9.
> **What you'll know after this file:** the middleware signature, how to read the three nested closures, and ShopList's three middleware (logging, API, persistence), including when each one runs relative to the reducer.

## Why it exists
Reducers must be pure, but real apps call servers, save files, and send analytics (problem P4). Middleware is the one sanctioned place for that work. It sits **between `dispatch` and the reducer**, sees every action, and can act before and after the state changes.

## The signature

```swift
public typealias Middleware<State, Action> =
    (_ getState: @escaping () -> State,
     _ dispatch: @escaping Dispatch<Action>)
    -> (_ next: @escaping Dispatch<Action>)
    -> Dispatch<Action>
```

Three nested functions look intimidating. Read them as **three moments in time**:

| Layer | Called | Receives | Use it for |
|---|---|---|---|
| Outer `{ getState, dispatch in` | Once, when the store is built | Read access to state; ability to start new actions | Capturing dependencies |
| Middle `{ next in` | Once, when the chain is built | The rest of the chain | — |
| Inner `{ action in` | **On every dispatch** | The action | The actual work |

The inner closure decides what happens to the action:

| Inner body does | Effect |
|---|---|
| `next(action)` | Pass it on unchanged (the normal case) |
| Work, then `next(action)` | Act on state **before** the reducer |
| `next(action)`, then work | Act on state **after** the reducer |
| Nothing (no `next`) | **Swallow** the action; the reducer never sees it |
| `next(otherAction)` | Transform it |
| `dispatch(newAction)` | Start a new action from the top of the chain |

## ShopList's three middleware

### 1. Logging: before and after

```swift
public func loggingMiddleware(
    log: @escaping (String) -> Void = { print($0) }
) -> Middleware<AppState, AppAction> {
    return { getState, _ in
        return { next in
            return { action in
                log("→ \(action)")
                next(action)                       // the reducer runs in here
                let state = getState()
                log("  = \(state.list.items.count) items, \(state.remainingCount) to buy, filter: \(state.filter.rawValue)")
            }
        }
    }
}
```

Because it's first in the list, it's the outermost layer: it logs the action before anyone else sees it and the state after everyone has finished. The `log` parameter is injected so tests can capture the lines.

### 2. API: turning one action into an async round trip

```swift
public func apiMiddleware(service: ShopListService) -> Middleware<AppState, AppAction> {
    return { _, dispatch in
        return { next in
            return { action in
                next(action)                       // let the reducer set isLoading = true
                guard case .loadItems = action else { return }
                Task { @MainActor in
                    do {
                        let items = try await service.fetchItems()
                        dispatch(.loadSucceeded(items))
                    } catch {
                        dispatch(.loadFailed(error.localizedDescription))
                    }
                }
            }
        }
    }
}
```

*How does `.loadItems` become a network round trip?*

```mermaid
sequenceDiagram
  participant V as View
  participant MW as apiMiddleware
  participant R as Reducer
  participant Svc as ShopListService
  V->>MW: .loadItems
  MW->>R: next(.loadItems)
  R-->>V: isLoading = true
  MW->>Svc: Task { await fetchItems() }
  Note right of MW: dispatch() returns now,<br/>UI stays responsive
  Svc-->>MW: items (or error)
  MW->>MW: dispatch(.loadSucceeded(items))
  Note over MW,R: re-enters at the top:<br/>logging → api → persistence → reducer
  R-->>V: items, isLoading = false
```

Key points:
- `next(action)` comes **first**, so the spinner appears before the request starts.
- The `Task` is not awaited. `dispatch` returns immediately; the result arrives later as a **new action**.
- `Task { @MainActor in … }` ensures the follow-up `dispatch` happens on the main actor, which the store requires.
- The service is a **protocol** (`ShopListService`), so tests inject a stub ([5.8](08-testing.md)).

### 3. Persistence: reacting to *changes*, not to actions

```swift
public func persistenceMiddleware(service: ShopListService) -> Middleware<AppState, AppAction> {
    return { getState, _ in
        return { next in
            return { action in
                let before = getState().list.items
                next(action)
                let after = getState().list.items
                if case .loadSucceeded = action { return }   // don't write back what we just read
                guard after != before else { return }
                Task { try? await service.save(after) }
            }
        }
    }
}
```

This one doesn't care *which* action ran. It compares the items before and after `next`, and saves if they differ. Add a new action next month, such as `.renameItem`, and saving works without touching this code.

## Order matters

*Why is the order `[logging, api, persistence]`?*

```mermaid
flowchart LR
  L["logging<br/>(outermost)"] --> A["api"] --> P["persistence"] --> R["reducer"]
```

- **Logging first** so it logs every action, including ones a later middleware might swallow, and sees the final state.
- **API before persistence** is arbitrary here, since neither swallows actions. If you added an "auth guard" middleware that swallows actions when logged out, it would go *before* api, so blocked requests never start.

A test checks the order: `A before → B before → reducer → B after → A after` (see `testMiddlewareRunsInOrderAroundTheReducer`).

> **Why not return effects from the reducer instead, as TCA does?** See the sidebar [5.5b — Why middleware, not effects?](05a-middleware-vs-effects.md).

## Other jobs middleware does well
| Middleware | What it does |
|---|---|
| Analytics | `next(action)`, then `analytics.track(action)` for chosen cases |
| Debounce / throttle | Delays `.search(query)` and cancels the previous `Task` |
| Auth guard | Swallows actions that need a session when there is none; dispatches `.showLogin` |
| Crash breadcrumbs | Keeps the last 50 actions to attach to crash reports |
| Thunks | Accepts `.run { dispatch in … }` actions that carry their own async code (redux-thunk style) |

## ⚓ Back to the example
- **Step 1.** The chain `logging → api → persistence → reduce` is assembled in `Store.init`.
- **Step 3.** `.loadItems`: logging prints `→ loadItems`; api calls `next`, then starts the `Task`; persistence sees no item change.
- **Step 4.** `.loadSucceeded`: dispatched by api; passes all three; persistence skips saving because of the `if case .loadSucceeded` guard.
- **Step 5.** `.addItem`: items changed, so persistence calls `service.save`.
- **Step 9.** The console log is the logging middleware's output, one entry per action.

## Failure behaviour
| Mistake | Effect |
|---|---|
| Forgetting `next(action)` | The action silently disappears; the UI never updates |
| Calling `next` twice | The reducer runs twice: double-added items |
| `dispatch(action)` instead of `next(action)` for the *same* action | Infinite loop: the action re-enters at the top forever |
| `dispatch` from a background thread (no `@MainActor` hop) | Compile error with ReduxKit's `@MainActor` store |
| Mutating shared state inside middleware | Reintroduces P2; middleware should only call services and dispatch |

---
← [5.4 — The Store](04-store.md) · Sidebars → [5.5a — TypeScript lens](05a-middleware-typescript-analogy.md), [5.5b — Why middleware, not effects?](05a-middleware-vs-effects.md) · Next → [5.6 — Connecting UIKit](06-connecting-uikit.md) · [Concept map](../03-concept-map.md)
