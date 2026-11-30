# 5.6 — Connecting UIKit

> **Where you are:** deep dive 6 of 8. **Example steps:** 2, 5, 6, 7.
> **What you'll know after this file:** how a view controller (VC) receives the store, subscribes, renders state, turns gestures into actions, and avoids retain cycles and wasted reloads.

## Why it exists
UIKit is imperative: you change views by calling methods on them. Redux is declarative: "here is the whole state, show it." The bridge is a VC that does only two things:

1. **State → UI:** a single `render(_ state:)` method.
2. **UI → Actions:** gesture handlers that call `store.dispatch`.

The VC owns no app data.

## The pattern

*What does the VC do in each direction?*

```mermaid
flowchart LR
  S[("Store")] -- "subscribe:<br/>render(state)" --> VC["ShopListViewController"]
  VC -- "configure" --> UI["table, spinner,<br/>segmented control"]
  UI -- "tap, swipe, add" --> VC
  VC -- "store.dispatch(action)" --> S
```

## Step by step in ShopList

### 1. Inject the store

```swift
final class ShopListViewController: UITableViewController {
    private let store: Store<AppState, AppAction>
    private var subscription: Subscription?
    private var items: [ShopItem] = []        // a render cache, NOT a source of truth

    init(store: Store<AppState, AppAction>) {
        self.store = store
        super.init(style: .insetGrouped)
    }
```

`items` here is just what the table is currently showing, so `numberOfRowsInSection` and `cellForRowAt` have something to read. It's always overwritten from state; the VC never edits it.

### 2. Subscribe in `viewDidLoad`

```swift
    override func viewDidLoad() {
        super.viewDidLoad()
        // … build views, add actions …

        subscription = store.subscribe { [weak self] state in
            self?.render(state)
        }
    }
```

- `[weak self]`: the store lives longer than the VC, so a strong capture would keep the VC alive forever (see the `[weak self]` article in the [startup series, 5.6](../../ios-app-startup/05-deep-dives/06-onboarding-button-closure.md)).
- The token is stored in `subscription`. When the VC is deallocated, the token goes with it and the store drops the closure.
- `subscribe` calls `render` immediately, so the first frame is already correct.

### 3. Render the whole state

```swift
    private func render(_ state: AppState) {
        filterControl.selectedSegmentIndex = Filter.allCases.firstIndex(of: state.filter) ?? 0
        state.list.isLoading ? spinner.startAnimating() : spinner.stopAnimating()

        if let message = state.list.errorMessage {
            tableView.backgroundView = label(message)
        } else if state.visibleItems.isEmpty && !state.list.isLoading {
            tableView.backgroundView = label("Nothing here")
        } else {
            tableView.backgroundView = nil
        }

        guard state.visibleItems != items else { return } // skip work when nothing visible changed
        items = state.visibleItems
        tableView.reloadData()
    }
```

`render` is **idempotent**: calling it twice with the same state gives the same screen. It doesn't ask "what changed?"; it sets everything. Cheap properties (segment index, spinner) are just set again. The one expensive operation, `reloadData()`, is guarded by an `Equatable` comparison of what the table shows.

For animated row changes, replace `reloadData()` with a `UITableViewDiffableDataSource` and apply a snapshot built from `state.visibleItems`. The diffable data source calculates inserts and deletes for you, which suits Redux's "give me the whole thing" style.

### 4. Dispatch from gestures

```swift
    // Row tap
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        store.dispatch(.toggleItem(id: items[indexPath.row].id))
    }

    // Segmented control
    filterControl.addAction(UIAction { [weak self] _ in
        guard let self else { return }
        self.store.dispatch(.setFilter(Filter.allCases[self.filterControl.selectedSegmentIndex]))
    }, for: .valueChanged)

    // "+" → alert → Add
    alert.addAction(UIAlertAction(title: "Add", style: .default) { [weak self, weak alert] _ in
        self?.store.dispatch(.add(alert?.textFields?.first?.text ?? ""))
    })

    // Swipe to delete
    let delete = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
        self?.store.dispatch(.deleteItem(id: id))
        done(true)
    }
```

None of these handlers change the UI themselves. Not even the checkmark: it appears because the reducer changes the state and the store calls `render`.

## Sharing the store across screens

```swift
// SceneDelegate
let list = UINavigationController(rootViewController: ShopListViewController(store: store))
let summary = UIHostingController(rootView: SummaryView().environmentObject(store))
```

Every VC that needs data gets the **same** instance through its initialiser. A detail screen pushed later would be created as `ItemDetailViewController(store: store, itemID: id)` and would subscribe on its own.

## Selecting a slice
Every subscriber is called on every action. For a screen that only needs one part of the state, ReduxKit has a `select` overload that remembers the last value and calls you only when it changes:

```swift
// ReduxKit/Store+Select.swift
extension Store {
    public func subscribe<Value: Equatable>(
        select: @escaping (State) -> Value,
        _ onChange: @escaping (Value) -> Void
    ) -> Subscription {
        var last: Value?
        return subscribe { state in
            let value = select(state)
            guard value != last else { return }
            last = value
            onChange(value)
        }
    }
}

// Usage: only called when the filter actually changes
filterSubscription = store.subscribe(select: \.filter) { [weak self] filter in
    self?.updateFilterBadge(filter)
}
```

ReSwift has the same feature: `store.subscribe(self) { $0.select(\.filter).skipRepeats() }`.

## ⚓ Back to the example
- **Step 2.** `viewDidLoad` → `subscribe` → `render(emptyState)`: segment "All", no spinner, "Nothing here".
- **Step 5.** Alert's *Add* → `dispatch(.add("Apples"))` → `render` with 4 items → `items != visibleItems` → `reloadData()`.
- **Step 6.** Row tap → `dispatch(.toggleItem(id:))` → `render` → checkmark on Milk.
- **Step 7.** Segment tap → `dispatch(.setFilter(.toBuy))` → `render` → `visibleItems` shorter → reload.

## Failure behaviour
| Mistake | Effect |
|---|---|
| `tableView.reloadRows` / `cell.accessoryType = .checkmark` in the tap handler | UI and state disagree as soon as the action is swallowed or changed |
| Editing `items` in the VC | It's overwritten at the next render; changes appear to vanish |
| Strong `self` in `subscribe` | VC leaks; it keeps rendering after being popped |
| Subscribing in `viewWillAppear` without cancelling | One more subscription on every appearance: `render` runs N times |
| Using row index after filtering changes | Wrong item toggled; dispatch IDs instead |

---
← [5.5 — Middleware](05-middleware.md) · Next → [5.7 — Connecting SwiftUI](07-connecting-swiftui.md) · [Concept map](../03-concept-map.md)
