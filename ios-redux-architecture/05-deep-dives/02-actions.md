# 5.2 — Actions: Everything That Can Happen

> **Where you are:** deep dive 2 of 8. **Example steps:** 5, 6, 7.
> **What you'll know after this file:** why actions are an `enum`, how to name them, how async work becomes several actions, and why IDs and timestamps are created *before* dispatch.

## Why it exists
Problem P2 was *changes from anywhere*. If every change must first be written down as a value, then all changes pass through one door (`dispatch`), and each one can be logged, inspected, and tested.

## What it is
An action is a **plain value that describes something that happened**. In JavaScript Redux it's an object like `{ type: "ADD_ITEM", name: "Milk" }`. In Swift an `enum` with associated values does the same job, and the compiler checks every case for you:

```swift
// ShopListCore/Actions.swift
public enum AppAction: Equatable {
    // User intents
    case addItem(id: UUID, name: String)
    case toggleItem(id: UUID)
    case deleteItem(id: UUID)
    case clearBought
    case setFilter(Filter)

    // Async lifecycle of "load the saved list"
    case loadItems
    case loadSucceeded([ShopItem])
    case loadFailed(String)
}
```

Because it's an `enum`, a reducer that forgets a case doesn't compile (unless it uses `default:`, which is why ShopList's reducers list every case).

## Enum vs. protocol
[ReSwift](https://github.com/ReSwift/ReSwift) and many hand-built stores define actions as types that conform to a marker protocol (`protocol Action {}`, `struct AddItem: Action`). Both work:

| | `enum AppAction` | `protocol Action` + structs |
|---|---|---|
| Exhaustive `switch` | ✅ compiler-checked | ❌ needs `as?` casts and `default` |
| Adding an action from another module | ❌ must edit the enum | ✅ just add a struct |
| `Equatable` for tests | ✅ synthesised | Per struct |
| Best for | One app module | Big apps with feature modules |

A middle path for modular apps: one enum per feature (`ListAction`, `AuthAction`) wrapped by the root enum (`case list(ListAction)`).

## Naming: events, not setters
Prefer names that say **what happened** over names that say **what to set**:

| Prefer | Avoid | Why |
|---|---|---|
| `toggleItem(id:)` | `setItems([ShopItem])` | The reducer, not the view, decides the new items |
| `loadSucceeded(items)` | `setLoading(false)` + `setItems(items)` | One event = one action; no half-applied states in between |
| `clearBought` | `deleteItem` called N times | One log line, one state change, one re-render |

## Async = several actions
A network call can't be one action, because the reducer is synchronous and pure. It becomes a **lifecycle** of actions:

*How does one async operation map to actions?*

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> Loading: loadItems
  Loading --> Loaded: loadSucceeded(items)
  Loading --> Failed: loadFailed(message)
  Failed --> Loading: loadItems
  Loaded --> Loading: loadItems
```

`loadItems` is dispatched by the UI. The other two are dispatched by `apiMiddleware` when the `Task` finishes ([5.5](05-middleware.md)).

## Action creators: where impurity goes
Reducers must be pure, so they can't call `UUID()` or `Date()`. ShopList creates the new item's ID **before** dispatch, in an *action creator*:

```swift
extension AppAction {
    public static func add(_ name: String) -> AppAction {
        .addItem(id: UUID(), name: name)
    }
}

// In the view controller
store.dispatch(.add("Apples"))
```

Now the action carries the ID, the reducer is deterministic, and a test can dispatch `.addItem(id: knownID, name: "Milk")` and assert the exact result.

## ⚓ Back to the example
- **Step 5.** `.add("Apples")` → `.addItem(id: 9F3C…, name: "Apples")`. The log shows the full action, ID included.
- **Step 6.** Tapping a row dispatches `.toggleItem(id: milk.id)`. The VC passes the **ID**, not the row index; indexes change when the filter changes, but IDs don't.
- **Step 7.** `.setFilter(.toBuy)` carries the chosen filter as data.

## Failure behaviour
| Mistake | Effect |
|---|---|
| `UUID()` / `Date()` inside the reducer | Tests can't predict output; replaying the log gives different results |
| Passing a row index instead of an ID | Wrong item toggled after filtering or sorting |
| `setX` actions everywhere | Logic leaks into views; Redux turns into a global variable with extra steps |
| `default:` in every reducer switch | New actions silently do nothing; the compiler can't warn you |

---
← [5.1 — State](01-state.md) · Next → [5.3 — Reducers](03-reducers.md) · [Concept map](../03-concept-map.md)
