# 5.1 — State: One Value for the Whole App

> **Where you are:** deep dive 1 of 8. **Example steps:** 1, 7.
> **What you'll know after this file:** how to model app state as Swift values, how to split it into slices, what belongs in it and what doesn't, and why derived data stays out.

## Why it exists
Problem P1 from [Part 1](../01-why.md) was *duplicated state*: two screens with two copies of `items`. The fix is to have **one** description of everything the app knows, and have every screen read from it.

## What it is
The state is a **plain value**, a tree of `struct`s, `enum`s, arrays, and optionals. It has no behaviour and no references to anything else.

```swift
// ShopListCore/State.swift
public struct ShopItem: Equatable, Identifiable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var isBought: Bool
}

public enum Filter: String, CaseIterable, Equatable, Sendable {
    case all = "All", toBuy = "To buy", bought = "Bought"
}

public struct ListState: Equatable {
    public var items: [ShopItem] = []
    public var isLoading = false
    public var errorMessage: String?
}

public struct AppState: Equatable {
    public var list = ListState()
    public var filter: Filter = .all
}
```

*How is the state tree shaped?*

```mermaid
flowchart TB
  A["AppState"] --> L["list: ListState"]
  A --> F["filter: Filter"]
  L --> I["items: [ShopItem]"]
  L --> LD["isLoading: Bool"]
  L --> E["errorMessage: String?"]
  I --> SI["ShopItem<br/>id, name, isBought"]
```

## Design rules

### Use value types
`struct` and `enum` have **value semantics**: assigning or passing them makes an independent copy. That gives you two Redux guarantees for free:

- A reducer can't secretly change the *old* state, because it only has a copy.
- A subscriber holding yesterday's state can't be changed under its feet.

Swift copies arrays lazily (copy-on-write), so "copying" `AppState` on every action is cheap until something is actually modified.

### Make it `Equatable`
`Equatable` lets subscribers skip work when nothing they care about changed (`guard state.visibleItems != items` in [5.6](06-connecting-uikit.md)), and it makes tests one-liners: `XCTAssertEqual(state, expected)`.

### Split into slices
`AppState` has a `list` slice and a `filter` slice. Each slice gets its own reducer ([5.3](03-reducers.md)). In a bigger app you'd add `auth`, `settings`, `cart`, and so on, each owned by one reducer.

### Model status explicitly
`isLoading` and `errorMessage` are part of the state, not something a VC tracks privately. That's why both tabs could show the loading state at step 3 without talking to each other. For more complex screens, an enum is even clearer:

```swift
enum Loadable<Value> { case idle, loading, loaded(Value), failed(String) }
```

### Keep derived data out
`remainingCount` and `visibleItems` are **not** stored. They're computed by selectors:

```swift
// ShopListCore/Selectors.swift
extension AppState {
    public var visibleItems: [ShopItem] {
        switch filter {
        case .all:    return list.items
        case .toBuy:  return list.items.filter { !$0.isBought }
        case .bought: return list.items.filter { $0.isBought }
        }
    }
    public var remainingCount: Int { list.items.filter { !$0.isBought }.count }
}
```

If `remainingCount` were stored, every reducer case that touches items would have to remember to update it (problem P6). Computed values can't drift.

## What belongs in the state, and what doesn't

| Put in the state | Keep out of the state |
|---|---|
| Data from the server or disk (`items`) | `UIView`s, `UIViewController`s, `UIImage`s |
| User choices that other screens care about (`filter`) | Services, `URLSession`, closures |
| Loading and error status | Derived values (use selectors) |
| Navigation state, *if* several places need to drive it | Purely local UI state: text being typed, scroll offset, an animation's progress |

**Rule of thumb:** if two places need it, or you'd want it in a bug report, it belongs in the store. If only one view cares and losing it is harmless, keep it in the view.

## ⚓ Back to the example
- **Step 1.** The store starts with `AppState()`: `list.items = []`, `isLoading = false`, `filter = .all`.
- **Step 7.** Tapping *To buy* changes only `filter`. `items` is untouched; the table shows fewer rows because the VC renders the `visibleItems` **selector**.

## Failure behaviour
| Mistake | Effect |
|---|---|
| State is a `class` | A reducer mutates the old instance; "before" and "after" are the same object, and change detection or logging breaks |
| Storing `remainingCount` | Counts drift after the first reducer case that forgets to update it |
| Two sources of truth (state *and* a VC property) | The original P1 bug returns |
| Putting `UIImage` / closures in state | Not `Equatable`, not testable, can't be logged or saved |

---
← [04 — Running example](../04-running-example.md) · Next → [5.2 — Actions](02-actions.md) · [Concept map](../03-concept-map.md)
