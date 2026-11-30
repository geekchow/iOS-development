# Part 4 — The Running Example: ShopList

> **Where you are:** Stage 4, the spine of the series.
> **What you'll know after this file:** the sample app, and one session with it traced at shallow depth. Every deep dive returns to these numbered steps.

## The app in three sentences

**ShopList** (in [`sample/`](sample/README.md)) is a shopping list with two tabs: **List**, a UIKit table where you add, tick off, swipe-delete, and filter items, and **Summary**, a SwiftUI screen with a progress bar, the bought items, and "Clear bought" / "Reload" buttons. Both tabs are connected to the **same** `Store<AppState, AppAction>`, created once in `SceneDelegate`. A fake server returns a saved list after 0.8 s, and every action is printed to the Xcode console by the logging middleware.

## The state, actions, and middleware at a glance

```swift
struct AppState  { var list: ListState; var filter: Filter }
struct ListState { var items: [ShopItem]; var isLoading: Bool; var errorMessage: String? }

enum AppAction {
    case addItem(id: UUID, name: String), toggleItem(id: UUID), deleteItem(id: UUID)
    case clearBought, setFilter(Filter)
    case loadItems, loadSucceeded([ShopItem]), loadFailed(String)
}

middleware: [loggingMiddleware, apiMiddleware, persistenceMiddleware]
```

## The story

**Alex** opens ShopList before going to the supermarket.

### Step 1: The store is created
`SceneDelegate` calls `makeShopListStore(service: FakeShopListService())`. The store starts with `AppState()`, an empty list with `filter = .all`, and builds its middleware chain: **logging → api → persistence → reducer**.

### Step 2: The screens subscribe
`ShopListViewController.viewDidLoad` calls `store.subscribe { render($0) }`; the store immediately calls `render` with the current (empty) state. `SummaryView` receives the store as an `@EnvironmentObject` and reads `store.state` in `body`.

### Step 3: Load
`SceneDelegate` dispatches `.loadItems`. The reducer sets `isLoading = true`; both screens re-render (List shows a spinner, Summary disables "Reload"). `apiMiddleware` starts a `Task` that calls `service.fetchItems()`.

### Step 4: The result arrives
0.8 s later, `apiMiddleware` dispatches `.loadSucceeded([Milk, Eggs ✓, Coffee beans])`. It goes through the whole chain again. The reducer stores the items and sets `isLoading = false`. List shows 3 rows; Summary shows "2 of 3 left to buy".

Console:
```
→ loadItems
  = 0 items, 0 to buy, filter: All
→ loadSucceeded([...Milk..., ...Eggs..., ...Coffee beans...])
  = 3 items, 2 to buy, filter: All
```

### Step 5: Add an item
Alex taps **+** and types "Apples". The VC dispatches `AppAction.add("Apples")`, an *action creator* that produces `.addItem(id: <new UUID>, name: "Apples")`. The reducer appends the item. `persistenceMiddleware` sees that the items changed and saves them.

### Step 6: Tick an item off (on the UIKit tab)
In the shop, Alex taps **Milk**. The VC dispatches `.toggleItem(id: milk.id)`. The reducer flips `isBought`. The List row gets a checkmark, and **without any extra code** the Summary tab now says "2 of 4 left to buy", because it reads the same state.

### Step 7: Filter
Alex taps **To buy** in the segmented control: `.setFilter(.toBuy)`. Only `filterReducer` reacts. The List renders `state.visibleItems`, a selector, so bought items disappear from the table but remain in the state.

### Step 8: Clear bought (on the SwiftUI tab)
On Summary, Alex taps **Clear bought items**: `.clearBought`. The reducer removes Milk and Eggs. Summary re-renders through `ObservableObject`, and List re-renders through its subscription. One action, two different UI frameworks, one state.

### Step 9: Read the log
The console now holds one line per action. Reading it from top to bottom tells you exactly how the app reached its current state, which is the debugging superpower Redux is known for.

## Which deep dive covers which steps

| Deep dive | Steps |
|---|---|
| 5.1 State | 1, 7 |
| 5.2 Actions | 5, 6, 7 |
| 5.3 Reducers | 3, 4, 5, 6, 7, 8 |
| 5.4 Store | 1, 2, 6 |
| 5.5 Middleware | 1, 3, 4, 5, 9 |
| 5.6 Connecting UIKit | 2, 5, 6, 7 |
| 5.7 Connecting SwiftUI | 2, 8 |
| 5.8 Testing | all (each step has a test) |

The [interactive demo](demo/redux-flow.html) lets you replay steps 3–8 and watch each action move through the chain.

---
← [03 — Concept map](03-concept-map.md) · Next → [5.1 — State](05-deep-dives/01-state.md)
