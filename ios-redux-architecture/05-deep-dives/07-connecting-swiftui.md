# 5.7 — Connecting SwiftUI

> **Where you are:** deep dive 7 of 8. **Example steps:** 2, 8.
> **What you'll know after this file:** how the same `Store` drives SwiftUI through `ObservableObject`, how to create bindings that dispatch, and how the `@Observable` macro changes the picture on iOS 17+.

## Why it exists
SwiftUI already works the Redux way: `body` is a function of state, and you never call "update the label". So the bridge is even thinner than in UIKit. The store just has to tell SwiftUI when to call `body` again.

## The bridge is one line
`Store` conforms to `ObservableObject`, and `reduce` calls `objectWillChange.send()` right before writing the new state ([5.4](04-store.md) ⑦). That's all SwiftUI needs.

```swift
// SceneDelegate (UIKit app hosting a SwiftUI tab)
let summary = UIHostingController(rootView: SummaryView().environmentObject(store))

// In a pure SwiftUI app it would be:
@main struct ShopListApp: App {
    @StateObject private var store = makeShopListStore(service: FakeShopListService())
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(store) }
    }
}
```

## The view

```swift
struct SummaryView: View {
    @EnvironmentObject private var store: Store<AppState, AppAction>

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ProgressView(value: store.state.progress) {
                        Text("\(store.state.remainingCount) of \(store.state.list.items.count) left to buy")
                    }
                }
                Section("Bought") {
                    ForEach(store.state.list.items.filter(\.isBought)) { item in
                        Button(item.name) { store.dispatch(.toggleItem(id: item.id)) }
                    }
                }
                Section {
                    Button("Clear bought items", role: .destructive) { store.dispatch(.clearBought) }
                        .disabled(store.state.remainingCount == store.state.list.items.count)
                    Button("Reload from server") { store.dispatch(.loadItems) }
                        .disabled(store.state.list.isLoading)
                }
            }
            .navigationTitle("Summary")
        }
    }
}
```

Same two directions as UIKit:
- **Read:** `store.state.…` and selectors (`progress`, `remainingCount`) in `body`.
- **Write:** `store.dispatch(…)` in button actions. There's no `@State` copy of the items.

## Bindings that dispatch
SwiftUI controls such as `Toggle`, `Picker`, and `TextField` want a `Binding`. A two-way binding straight into the state would break "state is read-only". Instead, build a binding whose `get` reads state and whose `set` dispatches. ReduxKit ships this helper (tested by `testBindingDispatchesInsteadOfMutating`):

```swift
// ReduxKit/Store+Select.swift
extension Store {
    func binding<Value>(
        _ get: @escaping (State) -> Value,
        send action: @escaping (Value) -> Action
    ) -> Binding<Value> {
        Binding(get: { get(self.state) }, set: { self.dispatch(action($0)) })
    }
}

// Usage
Picker("Filter", selection: store.binding(\.filter, send: AppAction.setFilter)) {
    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) }
}
.pickerStyle(.segmented)
```

The picker still *looks* two-way, but every change goes through `dispatch`, middleware, and the reducer. TCA's `store.binding(get:send:)` / `@BindingState` are fancier versions of the same idea.

## Local view state is fine
A text field's in-progress text doesn't need to be in the store:

```swift
struct AddItemField: View {
    @EnvironmentObject private var store: Store<AppState, AppAction>
    @State private var draft = ""                 // local, throw-away

    var body: some View {
        TextField("New item", text: $draft)
            .onSubmit {
                store.dispatch(.add(draft))       // only the *result* goes to the store
                draft = ""
            }
    }
}
```

## Performance: who re-renders?
With `ObservableObject`, **every** view that observes the store has its `body` re-evaluated after **every** action, even if the action changed something it doesn't show. SwiftUI then diffs the result, so the screen only changes where needed, but the `body` work still happens. For small apps that's fine. For large ones:

| Technique | How |
|---|---|
| Pass values down, not the store | Parent reads `store.state.x`; child takes `let x: X` (child body only re-runs when `x` changes, if the child is `Equatable`) |
| Scoped view stores | A small `ObservableObject` per screen that subscribes to the main store, selects its slice, and publishes only when that slice changes |
| `@Observable` (iOS 17+) | Field-level tracking, see below |

### With `@Observable` (iOS 17+)
The Observation framework tracks **which properties `body` actually read**. If `Store` used `@Observable` instead of `ObservableObject`, a view that only reads `store.state.filter` would *still* re-render on every action, because `state` is one property that is replaced each time. To benefit, either split the store's state into separate observable properties, or use scoped view stores like above. This is the main reason TCA introduced its own `@ObservableState` macro: to get per-field tracking on a single state value.

## ⚓ Back to the example
- **Step 2.** `SummaryView` gets the store from the environment; `body` reads `progress = 0`, "0 of 0 left to buy", and "Reload" is enabled.
- **Step 3–4.** `.loadItems` → `objectWillChange` → `body` re-runs with "Reload" disabled; after `.loadSucceeded`, "2 of 3 left to buy".
- **Step 6.** A tap on the **UIKit** tab updates this SwiftUI view, because both read the same `store.state`.
- **Step 8.** *Clear bought items* → `dispatch(.clearBought)` → the SwiftUI view re-renders through `objectWillChange` and the UIKit list through its subscription.

## Failure behaviour
| Mistake | Effect |
|---|---|
| `@State var items = store.state.list.items` | A copy, taken once; it never updates (P1 again) |
| `$store.state.filter` binding | Doesn't compile (`private(set)`), which is the point; use a dispatching binding |
| `@ObservedObject var store = makeStore()` inside a view | A new store every time the view is recreated; state resets randomly. Create it once (`@StateObject` at the root) and inject it |
| Forgetting `.environmentObject(store)` | Runtime crash: *No ObservableObject of type Store found* |

---
← [5.6 — Connecting UIKit](06-connecting-uikit.md) · Next → [5.8 — Testing](08-testing.md) · [Concept map](../03-concept-map.md)
