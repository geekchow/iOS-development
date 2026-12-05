# 5.3a — Sidebar: `filterReducer` Explained

> **Where you are:** a companion to [5.3 — Reducers](03-reducers.md). That file shows `filterReducer` and `appReducer` as the example of splitting a reducer by slice. This one goes through them line by line.
> **What you'll know after this file:** what each part of the signature means, how `if case let` pattern matching works, where the `filter` value comes from at runtime, and why the function is easy to test.

**Abbreviations used here:** UI (User Interface), VC (View Controller). The full list is in the [series overview](../00-overview.md#abbreviations).

---

## 1. The code, annotated

```swift
// Signature = Reducer<Filter, AppAction>, i.e. (Filter, AppAction) -> Filter.
// - `state` is ONLY the filter slice (.all / .toBuy / .bought), not the whole
//   AppState: this reducer can't touch the list even by accident.
// - `action` is the FULL AppAction enum: every dispatched action is offered to
//   every slice reducer, so each one must decide what to ignore.
// - Returns a new Filter value; nothing is mutated (Filter is a value type).
public func filterReducer(_ state: Filter, _ action: AppAction) -> Filter {
    // `if case` = pattern matching on ONE enum case, like a single-case `switch`.
    // Reads as: "if `action` is .setFilter, bind its associated value to the
    // new constant `filter` and run the body." Equivalent to:
    //     switch action { case .setFilter(let filter): return filter
    //                     default: return state }
    // The new state is simply the payload: the action already carries the
    // whole answer, so there is nothing to compute or validate.
    if case let .setFilter(filter) = action { return filter }

    // Every other action (.addItem, .toggleItem, .loadSucceeded, …) is not this
    // reducer's business: return the slice unchanged. Returning the same value
    // means subscribers using `select: \.filter` see no change and don't fire.
    return state
}
// Pure: same input → same output, no side effects, no clock/random/network.
// So a test is one line: XCTAssertEqual(filterReducer(.all, .setFilter(.bought)), .bought)

// The root reducer: hand each slice to its owner, with the same action,
// and assemble the results into a brand-new AppState.
public func appReducer(_ state: AppState, _ action: AppAction) -> AppState {
    AppState(
        list: listReducer(state.list, action),       // owns state.list
        filter: filterReducer(state.filter, action)  // owns state.filter
    )
}
```

The sections below expand on each comment.

---

## 2. The signature

```swift
public func filterReducer(_ state: Filter, _ action: AppAction) -> Filter
```

| Part | Type | Meaning |
|---|---|---|
| `state` | `Filter` | Only the **filter slice**, the value of `AppState.filter` *before* this action. The reducer never sees `list`, so it can't break it. |
| `action` | `AppAction` | The **whole** action enum. `appReducer` offers every action to every slice reducer, so this function has to recognise the one it cares about and ignore the rest. |
| return | `Filter` | The filter slice *after* the action. `Filter` is an enum (a value type), so returning a value creates no shared mutable state. |

This shape, `(Filter, AppAction) -> Filter`, is exactly `Reducer<Filter, AppAction>` from ReduxKit (`public typealias Reducer<State, Action> = (State, Action) -> State`). That is why it can also be plugged into `pullback(filterReducer, at: \AppState.filter)`.

---

## 3. `if case let`: pattern matching on one enum case

`AppAction` declares the case with an **associated value**:

```swift
public enum AppAction: Equatable {
    // …
    case setFilter(Filter)   // this case carries one Filter value
    // …
}
```

The line

```swift
if case let .setFilter(filter) = action { return filter }
//          ^^^^^^^^^^ ^^^^^^
//          the case   a new name for the value stored inside that case
```

reads as: *"if `action` is the `.setFilter` case, take its associated value, call it `filter`, and run the body."*

It is shorthand for a `switch` with one interesting case:

```swift
switch action {
case .setFilter(let filter): return filter
default:                     return state
}
```

Both of these spellings are the same as the original:

| Spelling | Note |
|---|---|
| `if case let .setFilter(filter) = action` | `let` placed before the pattern applies to every name inside it |
| `if case .setFilter(let filter) = action` | `let` placed next to the name; useful when a case has several values and you only bind some |

Why `if case` and not `==`? `action == .setFilter(.bought)` can only compare against a value you already know. `if case` matches the case **whatever its payload is** and gives you the payload.

---

## 4. Where `filter` comes from

`filter` is **not** a parameter or a property. It is a new local constant **created by the pattern itself**, and it only exists inside the `{ }` after the `if`. You could rename it (`.setFilter(let newValue)`) and nothing else would change.

Its **value** was put there by the UI. In [`ShopListViewController.swift`](../sample/ShopList/UIKit/ShopListViewController.swift), the segmented control dispatches:

```swift
filterControl.addAction(UIAction { [weak self] _ in
    guard let self else { return }
    self.store.dispatch(.setFilter(Filter.allCases[self.filterControl.selectedSegmentIndex]))
}, for: .valueChanged)
```

So the VC **packs** the user's choice into the action, and `if case let` **unpacks** it:

```mermaid
sequenceDiagram
    participant U as User
    participant VC as ShopListViewController
    participant S as Store
    participant AR as appReducer
    participant FR as filterReducer
    U->>VC: taps "Bought" (segment 2)
    VC->>VC: Filter.allCases[2] = .bought
    VC->>S: dispatch(.setFilter(.bought))
    S->>AR: (oldState, .setFilter(.bought))<br/>after middleware
    AR->>FR: (state.filter = .all, .setFilter(.bought))
    FR->>FR: if case let .setFilter(filter)<br/>filter = .bought
    FR-->>AR: returns .bought
    AR-->>S: new AppState(filter: .bought)
    S-->>VC: subscriber called, render(state)
```

Step by step:

1. The user taps **Bought**, which is segment index 2.
2. `Filter.allCases[2]` gives `.bought` (the enum is `CaseIterable`, and its order matches the segments).
3. The VC builds `.setFilter(.bought)`, with the value packed inside the action.
4. `store.dispatch` passes the action through the middleware to `appReducer`.
5. `appReducer` calls `filterReducer(state.filter, action)`.
6. `if case let .setFilter(filter) = action` unpacks it, so `filter` is `.bought`.
7. `return filter` makes `.bought` the new `AppState.filter`. The selector `visibleItems` then shows only bought items.

The same action can come from somewhere else. In SwiftUI, `store.binding(\.filter, send: AppAction.setFilter)` turns a `Picker` change into `.setFilter(newValue)`, and the reducer can't tell the difference.

### Three similar names, three different things

| Name | What it is | In the example |
|---|---|---|
| `state` (parameter) | The filter **before** the action | `.all` |
| `filter` (pattern constant) | The value carried **by the action** | `.bought` |
| `AppState.filter` (property) | Where the store **keeps** the current filter; `appReducer` writes the return value here | becomes `.bought` |

---

## 5. `return state`: ignoring everything else

Every other action (`.addItem`, `.toggleItem`, `.loadSucceeded`, …) reaches this function too, because `appReducer` sends each action to every slice reducer. None of them affect the filter, so the function returns its input unchanged.

This has a useful side effect. Subscribers that use `store.subscribe(select: \.filter)` compare the old and new values, see no change, and **don't fire**. `StoreTests` checks this: dispatching `.add("Milk")`, or the same `.setFilter(.bought)` twice, produces no extra callback.

Compare `listReducer`, which uses a full `switch` and has to list `.setFilter` explicitly (`case .setFilter: break`). Because `switch` must be exhaustive, every slice reducer that uses one has to mention every action. A reducer that reacts to only one action is clearer with `if case` and a fallback `return state`.

---

## 6. Pure, so trivially testable

`filterReducer` reads nothing but its two arguments and changes nothing outside itself: no clock, no randomness, no network, no singletons. Same input, same output, every time. So a test needs no store, no mocks, and no async waiting:

```swift
XCTAssertEqual(filterReducer(.all, .setFilter(.bought)), .bought)   // reacts
XCTAssertEqual(filterReducer(.toBuy, .clearBought), .toBuy)         // ignores
```

---

## 7. `appReducer`: putting the slices back together

```swift
public func appReducer(_ state: AppState, _ action: AppAction) -> AppState {
    AppState(
        list: listReducer(state.list, action),       // owns state.list
        filter: filterReducer(state.filter, action)  // owns state.filter
    )
}
```

- Each slice is handed to **its owner**, together with the **same** action.
- The results are assembled into a **brand-new** `AppState`; the old one is never mutated.
- Adding a third slice means adding one line here and writing one more small reducer. `combineReducers` + `pullback` ([5.3](03-reducers.md#the-generic-version-combinereducers-and-pullback)) produce the same thing generically.

---

## Conclusions

- `filterReducer` owns one slice (`Filter`), receives every action, and only reacts to `.setFilter`.
- `if case let .setFilter(filter) = action` is single-case pattern matching. It checks the case and **binds the associated value to a new constant named `filter`**.
- That value comes from the UI: the segmented control (or a SwiftUI binding) packs the user's choice into `.setFilter(…)`, and the reducer unpacks it.
- `return state` for every other action keeps the slice unchanged, so `select: \.filter` subscribers stay quiet.
- Being pure makes it a one-line test, and `appReducer` assembles slices like this one into the new `AppState`.

---
← [5.3 — Reducers](03-reducers.md) · Next → [5.4 — The Store](04-store.md) · [Concept map](../03-concept-map.md)
