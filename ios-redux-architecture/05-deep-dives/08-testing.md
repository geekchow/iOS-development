# 5.8 — Testing a Redux App

> **Where you are:** deep dive 8 of 8. **Example steps:** all of them.
> **What you'll know after this file:** the three layers of tests a Redux app needs, how each one looks in ShopList's 15 tests, and how to test async middleware without sleeping.

## Why it's easy
Redux pushes nearly all logic into pure functions (reducers, selectors) and a few small, injected side-effect functions (middleware). Neither needs a simulator, a window, or a view controller. ShopList's tests run on macOS with `swift test` in well under a second.

*Which parts need which kind of test?*

```mermaid
flowchart TB
  subgraph Pure["Pure: input → output"]
    R["Reducers"]
    Sel["Selectors"]
  end
  subgraph Wired["Wired: real Store + stubs"]
    St["Store (subscribe, order)"]
    MW["Middleware (async, logging)"]
  end
  subgraph UI["UI (optional)"]
    Snap["Snapshot / UI tests"]
  end
  Pure --> Wired --> UI
```

Most tests should be in the top box: they're the cheapest and catch the most.

## Layer 1: reducers and selectors
No store, no mocks, no `async`. Give a state and an action, assert on the result.

```swift
func testToggleFlipsOnlyTheMatchingItem() {
    let eggs = ShopItem(id: UUID(), name: "Eggs")
    let start = AppState(list: ListState(items: [ShopItem(id: milkID, name: "Milk"), eggs]))
    let state = appReducer(start, .toggleItem(id: milkID))
    XCTAssertTrue(state.list.items[0].isBought)
    XCTAssertEqual(state.list.items[1], eggs)
}

func testLoadLifecycle() {
    var state = appReducer(AppState(), .loadItems)
    XCTAssertTrue(state.list.isLoading)
    state = appReducer(state, .loadFailed("Offline"))
    XCTAssertFalse(state.list.isLoading)
    XCTAssertEqual(state.list.errorMessage, "Offline")
    state = appReducer(state, .loadItems)
    XCTAssertNil(state.list.errorMessage)
}
```

Because the new item's ID comes from the action (see [5.2](02-actions.md)), `testAddItemAppendsTrimmedName` can assert the **exact** resulting value, ID included.

## Layer 2: the store and middleware

### Subscriptions
```swift
func testSubscriberGetsCurrentStateThenEveryChange() {
    let store = Store(initialState: AppState(), reducer: appReducer)
    var seen: [Int] = []
    let subscription = store.subscribe { seen.append($0.list.items.count) }

    store.dispatch(.add("Milk"))
    store.dispatch(.add("Eggs"))
    XCTAssertEqual(seen, [0, 1, 2])            // immediate call + one per action

    subscription.cancel()
    store.dispatch(.add("Tea"))
    XCTAssertEqual(seen, [0, 1, 2])            // nothing after cancel
}
```

### Middleware order
A tracing middleware records when it runs relative to the reducer:
```swift
XCTAssertEqual(trace, ["A before", "B before", "reducer", "B after", "A after"])
```

### Async middleware, without `sleep`
Inject a stub service and wait for the **state** you expect, using a subscription plus an expectation:

```swift
struct StubService: ShopListService {
    var result: Result<[ShopItem], Error>
    func fetchItems() async throws -> [ShopItem] { try result.get() }
    func save(_ items: [ShopItem]) async throws {}
}

func testLoadItemsSuccess() async {
    let items = [ShopItem(id: UUID(), name: "Bread")]
    let store = makeShopListStore(service: StubService(result: .success(items)), log: { _ in })

    let done = expectation(description: "loaded")
    var states: [ListState] = []
    let subscription = store.subscribe { state in
        states.append(state.list)
        if !state.list.items.isEmpty { done.fulfill() }
    }

    store.dispatch(.loadItems)
    await fulfillment(of: [done], timeout: 1)

    XCTAssertEqual(states.map(\.isLoading), [false, true, false])  // the whole history
    XCTAssertEqual(store.state.list.items, items)
    subscription.cancel()
}
```

The assertion on `states.map(\.isLoading)` checks the **sequence** of states the UI saw: idle, loading, loaded. That's a UI-level guarantee proven without any UI.

The test uses `makeShopListStore`, the same function the app uses, so the test runs the real middleware chain.

## Layer 3: UI
With logic covered above, UI tests only have to prove that `render` maps state to views correctly. Two cheap options:
- **Snapshot tests:** create the VC with a store whose `initialState` is a specific state, then snapshot it. Every screen state (loading, error, empty, full) is one line of setup.
- **Previews:** `SummaryView().environmentObject(makeShopListStore(service: FakeShopListService(), initialState: .sample))`.

## Running the tests

```bash
cd ios-redux-architecture/sample/ReduxKit
swift test
```

```
Test Suite 'ReducerTests' passed …  Executed 7 tests, with 0 failures
Test Suite 'StoreTests'   passed …  Executed 8 tests, with 0 failures
Executed 15 tests, with 0 failures (0 unexpected)
```

## ⚓ Back to the example
| Step | Test |
|---|---|
| 2 Subscribe | `testSubscriberGetsCurrentStateThenEveryChange` |
| 3–4 Load (success / failure) | `testLoadItemsSuccess`, `testLoadItemsFailure`, `testLoadLifecycle` |
| 5 Add | `testAddItemAppendsTrimmedName`, `testAddBlankItemIsIgnored` |
| 6 Toggle | `testToggleFlipsOnlyTheMatchingItem` |
| 7 Filter / selectors | `testFilterAndSelectors` |
| 8 Clear / delete (immutability) | `testReducerDoesNotMutateItsInput` |
| 9 Log | `testLoggingMiddlewareLogsActionAndResult` |
| Chain | `testMiddlewareRunsInOrderAroundTheReducer`, `testMiddlewareCanSwallowAnAction` |
| `combineReducers` | `testCombineReducersAndPullbackMatchHandWrittenRoot` |
| `select` / `binding` helpers | `testSelectSubscriptionSkipsRepeats`, `testBindingDispatchesInsteadOfMutating` |

## Failure behaviour
| Mistake | Effect |
|---|---|
| `Task.sleep` in tests to "wait for the network" | Slow and flaky; wait for a state with an expectation instead |
| Using the real network service | Tests fail offline; always inject a stub |
| Not cancelling the subscription in async tests | The closure can outlive the test and fulfil an expectation twice |
| Testing views instead of reducers | Slow tests that break when layout changes |

---
← [5.7 — Connecting SwiftUI](07-connecting-swiftui.md) · Next → [06 — Walkthrough](../06-walkthrough.md) · [Concept map](../03-concept-map.md)
