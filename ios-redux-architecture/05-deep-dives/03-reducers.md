# 5.3 — Reducers: Pure State Transitions

> **Where you are:** deep dive 3 of 8. **Example steps:** 3–8.
> **What you'll know after this file:** what "pure" means in practice, how to write a reducer in Swift, how to split it by slice, and how `combineReducers` and `pullback` put the pieces back together.

## Why it exists
Something has to decide how each action changes the state. If that "something" is a pure function, it can't have hidden inputs or hidden effects, so it's easy to understand and trivial to test.

## What it is

```swift
// ReduxKit/Store.swift
public typealias Reducer<State, Action> = (State, Action) -> State
```

The name comes from `Array.reduce`: if you have a list of actions, the current state is `actions.reduce(initialState, reducer)`. That's literally true, and it's why replaying a log of actions reproduces a bug.

### Pure means
| A reducer may | A reducer may not |
|---|---|
| Read its two parameters | Read globals, singletons, `UserDefaults`, the clock |
| Build and return a new state | Call the network, write files, print analytics |
| Call other pure functions | Generate `UUID()` or random numbers |
| | Dispatch actions (ReduxKit enforces this with a `precondition`) |

## Writing one in Swift
Swift's `var` copy makes this pleasant: copy the input, mutate the copy, return it. The caller's value is never affected.

```swift
// ShopListCore/Reducers.swift
public func listReducer(_ state: ListState, _ action: AppAction) -> ListState {
    var state = state                       // local copy (value type)
    switch action {
    case let .addItem(id, name):
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return state }
        state.items.append(ShopItem(id: id, name: trimmed))

    case let .toggleItem(id):
        if let index = state.items.firstIndex(where: { $0.id == id }) {
            state.items[index].isBought.toggle()
        }

    case let .deleteItem(id):
        state.items.removeAll { $0.id == id }

    case .clearBought:
        state.items.removeAll { $0.isBought }

    case .loadItems:
        state.isLoading = true
        state.errorMessage = nil

    case let .loadSucceeded(items):
        state.isLoading = false
        state.items = items

    case let .loadFailed(message):
        state.isLoading = false
        state.errorMessage = message

    case .setFilter:
        break // not this reducer's business
    }
    return state
}
```

Validation ("ignore blank names") lives in the reducer too. It's a business rule, so it belongs where all the other rules are, not in the alert's button handler.

## Splitting by slice
Each slice of state has exactly one reducer that owns it:

```swift
public func filterReducer(_ state: Filter, _ action: AppAction) -> Filter {
    if case let .setFilter(filter) = action { return filter }
    return state
}

public func appReducer(_ state: AppState, _ action: AppAction) -> AppState {
    AppState(
        list: listReducer(state.list, action),
        filter: filterReducer(state.filter, action)
    )
}
```

> **Line by line:** [5.3a — Sidebar: `filterReducer` explained](03a-filter-reducer-explained.md) covers the signature, the `if case let` syntax, and where the `filter` value comes from.

Every action is offered to every slice reducer; each one reacts to the actions it cares about and returns its slice unchanged for the rest.

*How does one action flow through the split reducers?*

```mermaid
flowchart LR
  A["action"] --> AR["appReducer"]
  S["AppState"] --> AR
  AR -- "state.list" --> LR["listReducer"]
  AR -- "state.filter" --> FR["filterReducer"]
  LR --> N["new AppState"]
  FR --> N
```

## The generic version: `combineReducers` and `pullback`
Writing `appReducer` by hand is clearest for two slices. With ten, two small helpers in ReduxKit remove the repetition:

```swift
// ReduxKit/CombineReducers.swift
/// Runs several reducers over the same state, in order.
public func combineReducers<State, Action>(
    _ reducers: Reducer<State, Action>...
) -> Reducer<State, Action> {
    return { state, action in
        reducers.reduce(state) { current, reducer in reducer(current, action) }
    }
}

/// Lifts a reducer over one slice into a reducer over the whole state.
public func pullback<State, Slice, Action>(
    _ reducer: @escaping Reducer<Slice, Action>,
    at keyPath: WritableKeyPath<State, Slice>
) -> Reducer<State, Action> {
    return { state, action in
        var state = state
        state[keyPath: keyPath] = reducer(state[keyPath: keyPath], action)
        return state
    }
}

// Same behaviour as the hand-written appReducer (a test checks this):
let generic: Reducer<AppState, AppAction> = combineReducers(
    pullback(listReducer,   at: \AppState.list),
    pullback(filterReducer, at: \AppState.filter)
)
```

`pullback` is the same idea TCA uses (there it's called `Scope`): a feature's reducer knows only its own slice, and is "pulled back" to work on the app state.

## ⚓ Back to the example
| Step | Action | Reducer that reacts | Change |
|---|---|---|---|
| 3 | `.loadItems` | `listReducer` | `isLoading = true`, `errorMessage = nil` |
| 4 | `.loadSucceeded([...])` | `listReducer` | `items = [...]`, `isLoading = false` |
| 5 | `.addItem(id, "Apples")` | `listReducer` | append |
| 6 | `.toggleItem(milk.id)` | `listReducer` | Milk `isBought = true` |
| 7 | `.setFilter(.toBuy)` | `filterReducer` | `filter = .toBuy` |
| 8 | `.clearBought` | `listReducer` | remove bought |

## Failure behaviour
| Mistake | Effect |
|---|---|
| Side effect in a reducer (network, save) | Runs again on every replay or test; can't be tested without mocks |
| Dispatching from a reducer | ReduxKit: `precondition` crash, *"Reducers must not dispatch actions."* Otherwise: re-entrant updates and subscribers seeing half-finished states |
| Two reducers writing the same slice | Order-dependent bugs; whoever runs last wins |
| Heavy work in a reducer (sorting 10k items on every action) | Main-thread jank: reducers run on the main actor ([7.4](../07-next-steps.md)) |

---
← [5.2 — Actions](02-actions.md) · Next → [5.4 — The Store](04-store.md) · [Concept map](../03-concept-map.md)
