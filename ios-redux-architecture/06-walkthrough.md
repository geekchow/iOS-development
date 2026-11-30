# Part 6 — Full Walkthrough: One Tap, Every Layer

> **Where you are:** Stage 6, everything together at full depth.
> **What you'll know after this file:** exactly what runs, in which order, on which thread, when Alex taps **Milk** on the List tab (step 6), and how the async load (steps 3–4) differs.

## Starting point
The load has finished (step 4) and Alex has added Apples (step 5):

```swift
AppState(
  list: ListState(items: [Milk, Eggs ✓, Coffee beans, Apples], isLoading: false, errorMessage: nil),
  filter: .all
)
```

Subscribers: the List VC's `render` closure. Observers: `SummaryView` through `objectWillChange`.

## The tap, line by line

*What happens between the finger and both screens updating?*

```mermaid
sequenceDiagram
  autonumber
  participant U as UIKit (main run loop)
  participant VC as ShopListViewController
  participant S as Store
  participant L as logging
  participant A as api
  participant P as persistence
  participant R as appReducer
  participant SW as SummaryView
  U->>VC: didSelectRowAt [0]
  VC->>S: dispatch(.toggleItem(id: milk))
  S->>L: dispatchFunction(action)
  L->>L: log "→ toggleItem(...)"
  L->>A: next(action)
  A->>P: next(action) (not .loadItems: no Task)
  P->>P: before = items
  P->>S: next(action) = reduce
  S->>S: objectWillChange.send()
  S->>R: reducer(state, action)
  R-->>S: new state (Milk ✓)
  S->>VC: render(state)
  VC->>VC: visibleItems changed → reloadData()
  S-->>P: return
  P->>P: after != before → Task { save }
  P-->>A: return
  A-->>L: return
  L->>L: log "= 4 items, 2 to buy"
  L-->>VC: dispatch returns
  Note over SW: next frame: SwiftUI re-runs body<br/>"2 of 4 left to buy"
```

| # | Where | What happens | Code |
|---|---|---|---|
| 1 | UIKit | The run loop delivers the touch; the table calls the delegate | `tableView(_:didSelectRowAt:)` |
| 2 | VC | Turns the gesture into data, using the item's **ID** | `store.dispatch(.toggleItem(id: items[indexPath.row].id))` |
| 3 | Store | Calls the pre-built chain | `dispatchFunction(action)` |
| 4–5 | logging | Logs, then passes on | `log("→ …"); next(action)` |
| 6 | api | Not `.loadItems`, so it just passes on | `next(action); guard case .loadItems …` |
| 7–8 | persistence | Snapshots items, passes on | `let before = …; next(action)` |
| 9 | Store | Tells SwiftUI a change is coming | `objectWillChange.send()` |
| 10–11 | Reducer | `listReducer` finds Milk by ID and flips `isBought`; `filterReducer` returns `.all` unchanged | `state.items[index].isBought.toggle()` |
| 12–13 | Store → VC | The **only** state write, then the subscriber loop; the VC sees `visibleItems` differ and reloads | `state = reducer(…)`; `render(state)` |
| 14–15 | persistence | Items changed, so it starts a save `Task` (runs later) | `Task { try? await service.save(after) }` |
| 16–19 | logging | Reads the final state and logs it | `log("  = 4 items, 2 to buy, filter: All")` |
| — | SwiftUI | On the next render pass, `SummaryView.body` re-runs: progress 50 %, Milk under "Bought" | `store.state.progress` |

**Everything from 2 to 19 is synchronous on the main thread.** When `dispatch` returns to the VC, the table has already reloaded and the state is final. Only the save (`Task`) and SwiftUI's re-render happen after.

## The async load, for contrast (steps 3–4)

*How does an async action differ?*

```mermaid
sequenceDiagram
  participant SD as SceneDelegate
  participant S as Store + chain
  participant R as Reducer
  participant T as Task (async)
  participant Svc as FakeShopListService
  SD->>S: dispatch(.loadItems)
  S->>R: (via logging → api → persistence)
  R-->>S: isLoading = true
  S-->>SD: render spinner, dispatch returns
  S->>T: api starts Task { @MainActor }
  T->>Svc: await fetchItems()
  Note over T,Svc: 0.8 s, main thread free
  Svc-->>T: [Milk, Eggs ✓, Coffee beans]
  T->>S: dispatch(.loadSucceeded(items))
  S->>R: (whole chain again)
  R-->>S: items, isLoading = false
  S-->>SD: render table
```

Differences from the tap:
1. One user intent produced **two** dispatches, separated in time.
2. The second dispatch comes from **middleware**, not from a view, but it goes through exactly the same chain and reducer. Logging, persistence (which skips `.loadSucceeded`), and both screens treat it like any other action.
3. Between the two, the app is fully interactive, and that opens a real race (problem P5 from [Part 1](01-why.md)). Suppose Alex adds Apples during the 0.8 s on a fresh launch:
   - `.addItem` is processed normally: the state now holds `[Apples]`.
   - `persistenceMiddleware` sees the items change and **saves `[Apples]` over the server's three items**.
   - `.loadSucceeded([Milk, Eggs, Coffee beans])` arrives (the response the server prepared when it was asked) and **replaces** `items`, so Apples disappears from the screen.

   The screen shows the old three items while the server holds only Apples. Redux doesn't prevent this, but it makes it *visible*: the log shows `loadItems`, `addItem`, `loadSucceeded` in exactly that order, and the [demo](demo/redux-flow.html) lets you reproduce it step by step. Fixes: merge in the reducer instead of replacing; ignore stale responses using a request ID carried in the action; or don't persist until the first load has finished (a `hasLoaded` flag in state that `persistenceMiddleware` checks).

## The log tells the whole story

```
→ loadItems
  = 0 items, 0 to buy, filter: All
→ loadSucceeded([...])
  = 3 items, 2 to buy, filter: All
→ addItem(id: 9F3C…, name: "Apples")
  = 4 items, 3 to buy, filter: All
→ toggleItem(id: EF36…)
  = 4 items, 2 to buy, filter: All
→ setFilter(ShopListCore.Filter.toBuy)
  = 4 items, 2 to buy, filter: To buy
→ clearBought
  = 2 items, 2 to buy, filter: To buy
```

Feed these actions into `appReducer` starting from `AppState()` and you get exactly the same final state. That's **time-travel debugging** in its simplest form: record actions, replay them, and step backwards and forwards.

## The same walkthrough, interactively
[`demo/redux-flow.html`](demo/redux-flow.html) animates both sequences: pick an action, and watch it light up each middleware, the reducer, the state diff, and both screens in turn.

---
← [5.8 — Testing](05-deep-dives/08-testing.md) · Next → [07 — Pitfalls & next steps](07-next-steps.md)
