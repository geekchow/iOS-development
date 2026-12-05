# 5.7a — Sidebar: UIKit vs. SwiftUI

> **Where you are:** a companion to [5.6 — Connecting UIKit](06-connecting-uikit.md) and [5.7 — Connecting SwiftUI](07-connecting-swiftui.md). ShopList has one screen in each framework: `ShopListViewController` (UIKit) and `SummaryView` (SwiftUI). This sidebar explains how the two frameworks differ, using those two screens.
> **What you'll know after this file:** the one idea that separates the two frameworks (imperative vs. declarative), how that changes the way views, state, layout, lifecycle, and navigation work, how they interoperate, and how to choose between them.

**Abbreviations used here:** UI (User Interface), VC (View Controller), MVC (Model-View-Controller), MVVM (Model-View-ViewModel), API (Application Programming Interface), OS (Operating System), DSL (Domain-Specific Language). The full list is in the [series overview](../00-overview.md#abbreviations).

---

## 1. The one-sentence difference

| | **UIKit** (2008, iOS 2) | **SwiftUI** (2019, iOS 13) |
|---|---|---|
| Style | **Imperative.** You tell the screen *how to change*: "set this label's text, reload that table." | **Declarative.** You describe *what the screen is* for a given state; the framework works out the changes. |
| Core question you answer | "What do I do when X happens?" | "What does the UI look like when state is S?" |
| Mental model | `UI = objects you mutate over time` | `UI = f(state)` |

Everything else in this file follows from that row.

```mermaid
flowchart LR
    subgraph UIKit["UIKit: imperative"]
        E1["Event<br/>(tap, network reply)"] --> C1["Your code updates<br/>the model"]
        C1 --> M1["Your code mutates<br/>each affected view"]
        M1 --> V1["Views on screen"]
    end
    subgraph SwiftUI["SwiftUI: declarative"]
        E2["Event"] --> S2["Your code changes<br/>state"]
        S2 --> B2["Framework calls<br/>body again"]
        B2 --> D2["Framework diffs old<br/>and new description"]
        D2 --> V2["Views on screen"]
    end
```

In UIKit, **you** own step 3 ("mutate each affected view"), so forgetting one view gives you an out-of-sync screen. In SwiftUI, the framework owns it, and you can't forget.

---

## 2. Side by side in ShopList

Both screens below show the same store data. Look at **who updates the screen**.

**UIKit** ([`ShopListViewController.swift`](../sample/ShopList/UIKit/ShopListViewController.swift)): the VC subscribes, and its `render` method mutates each view by hand.

```swift
subscription = store.subscribe { [weak self] state in
    self?.render(state)
}

private func render(_ state: AppState) {
    filterControl.selectedSegmentIndex = Filter.allCases.firstIndex(of: state.filter) ?? 0
    state.list.isLoading ? spinner.startAnimating() : spinner.stopAnimating()
    // ... background view, then:
    guard state.visibleItems != items else { return }
    items = state.visibleItems
    tableView.reloadData()          // you decide what to reload
}
```

**SwiftUI** ([`SummaryView.swift`](../sample/ShopList/SwiftUI/SummaryView.swift)): the view just *reads* state; there's no `render`, no subscription, no `reloadData`.

```swift
struct SummaryView: View {
    @EnvironmentObject private var store: Store<AppState, AppAction>

    var body: some View {
        List {
            ProgressView(value: store.state.progress) {
                Text("\(store.state.remainingCount) of \(store.state.list.items.count) left to buy")
            }
            Button("Reload from server") { store.dispatch(.loadItems) }
                .disabled(store.state.list.isLoading)
        }
    }
}
```

Notice that Redux made the UIKit screen *behave* declaratively: `render(state)` is a hand-written `body`. That is why Redux fits UIKit so well, and why SwiftUI barely needs it as a rendering bridge (see [5.7](07-connecting-swiftui.md)).

---

## 3. Dimension by dimension

| Dimension | UIKit | SwiftUI |
|---|---|---|
| **Building block** | `UIView` / `UIViewController`: **classes**, long-lived objects with identity | `View`: a **struct**, a cheap, throwaway *description*; recreated often |
| **Where state lives** | Stored properties on the VC or view; you keep them in sync | Property wrappers: `@State`, `@Binding`, `@StateObject`, `@ObservedObject`, `@EnvironmentObject`, and `@Observable` (iOS 17+) |
| **Updating the screen** | Manual: set properties, call `reloadData()`, `setNeedsLayout()` | Automatic: change state → `body` re-evaluated → diff applied |
| **Events** | Target-action, delegates, `UIAction` closures, notifications | Closures on controls (`Button { }`), `.onChange`, `.task`, bindings |
| **Layout** | Auto Layout constraints (or frames); powerful but verbose | Stacks (`HStack`/`VStack`/`ZStack`), `Grid`, modifiers, the `Layout` protocol |
| **Lists** | `UITableView` / `UICollectionView` with data sources, cell reuse, diffable data sources | `List`, `ForEach`, `LazyVStack`; identity via `Identifiable` |
| **Navigation** | Commands to containers: `UINavigationController` push/pop, `present(_:animated:)` (details in §5) | State-driven: `NavigationStack(path:)`, `.sheet(item:)`, `.fullScreenCover` (details in §5) |
| **Lifecycle** | Rich, explicit: `viewDidLoad`, `viewWillAppear`, `viewDidLayoutSubviews`, `deinit` | Minimal: `.onAppear`, `.onDisappear`, `.task`; a view struct has no meaningful lifetime of its own |
| **Memory pitfalls** | Retain cycles in closures: `[weak self]` everywhere (see the [closures sidebar](../../ios-app-startup/05-deep-dives/06a-trailing-and-escaping-closures.md)) | Views are value types, so far fewer cycles; pitfalls move to *ownership* (`@StateObject` vs `@ObservedObject`) |
| **Animation** | `UIView.animate(withDuration:)`, Core Animation layers | `withAnimation { }`, `.animation(_:value:)`, `.transition` — animate a *state change* |
| **Preview / iteration** | Build and run (or Storyboard / Interface Builder) | `#Preview` live canvas in Xcode |
| **Platforms** | iOS, iPadOS, tvOS, Mac Catalyst | iOS, iPadOS, macOS, watchOS, tvOS, visionOS from one code base |
| **Maturity & control** | ~18 years old; every API, every edge case, fine-grained control | Younger; some gaps still require dropping to UIKit; behaviour shifts between OS versions |
| **Minimum OS** | Any iOS | iOS 13+, realistically iOS 16/17+ for a smooth experience |
| **Typical architecture** | MVC (Apple's default), MVVM, Coordinators, VIPER, Redux | MVVM-ish with observable models, or unidirectional (Redux, TCA) |

---

## 4. Views are objects in UIKit, descriptions in SwiftUI

This is the difference people trip over most.

- A `UILabel` **is** the thing on screen. It exists until it's removed; you can hold a reference and change it later.
- A SwiftUI `Text("Hi")` is a **value describing** a label. SwiftUI may build it, compare it, and discard it many times per second. Behind the scenes SwiftUI keeps its own long-lived render tree and updates *that*.

Consequences:

| Because SwiftUI views are descriptions… | …you should |
|---|---|
| `body` can run often | Keep `body` cheap and free of side effects (no network calls, no `print`-and-mutate) |
| A view struct can be recreated anytime | Don't create owned objects with plain `let`/`@ObservedObject`; use `@StateObject` / `@State` so SwiftUI keeps them alive |
| You never hold a reference to "the label" | Express change by changing **state**, never by "reaching into" a view |

---

## 5. Navigation in depth

Navigation shows the imperative-vs-declarative split more clearly than anything else. Both frameworks can build the same screen flows, but they disagree about **what the truth is**:

- In **UIKit**, the truth is the **stack of view controller objects** held by a container (`UINavigationController`, `UITabBarController`, the presenting VC). You navigate by **calling methods** on those containers: *push this*, *pop that*, *present this*.
- In **SwiftUI** (iOS 16+), the truth is **your state**: an array of values, an optional item, a `Bool`. You navigate by **changing that state**, and the framework pushes, pops, presents, or dismisses to match.

```mermaid
flowchart LR
    subgraph UK["UIKit: navigation is a command"]
        T1["Tap on row"] --> P1["navigationController<br/>.pushViewController(vc)"]
        P1 --> S1["Container's VC stack<br/>(the truth)"]
        S1 --> D1["Screen"]
    end
    subgraph SU["SwiftUI: navigation is state"]
        T2["Tap on row"] --> P2["path.append(item)"]
        P2 --> S2["path: [Item]<br/>(the truth)"]
        S2 --> F2["NavigationStack<br/>matches the path"]
        F2 --> D2["Screen"]
    end
```

### 5.1 The building blocks

| Pattern | UIKit | SwiftUI |
|---|---|---|
| Drill-down stack (push/pop) | `UINavigationController` | `NavigationStack` (iOS 16+; replaces the deprecated `NavigationView`) |
| Tabs | `UITabBarController` | `TabView` (with `selection:` binding for programmatic switching) |
| Sidebar / master-detail (iPad, Mac) | `UISplitViewController` | `NavigationSplitView` (two or three columns) |
| Modal sheet | `present(_:animated:)` with `.pageSheet` / `.formSheet` | `.sheet(isPresented:)` / `.sheet(item:)` |
| Full-screen modal | `modalPresentationStyle = .fullScreen` | `.fullScreenCover(isPresented:)` / `(item:)` |
| Half-height sheet | `sheetPresentationController.detents = [.medium(), .large()]` | `.presentationDetents([.medium, .large])` |
| Popover (iPad) | `.popover` style + `popoverPresentationController` | `.popover(isPresented:)` |
| Alert / action sheet | `UIAlertController` (`.alert` / `.actionSheet`) | `.alert(_:isPresented:)` / `.confirmationDialog` |
| Storyboard transitions | Segues (`performSegue`, `prepare(for:sender:)`) | No equivalent; everything is in code |

### 5.2 Push and pop

**UIKit:** build the next VC yourself and hand it to the navigation controller.

```swift
// Push: create the object, then command the container.
override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    let detail = ItemDetailViewController(item: items[indexPath.row])
    navigationController?.pushViewController(detail, animated: true)
}

// Pop: more commands.
navigationController?.popViewController(animated: true)        // back one
navigationController?.popToRootViewController(animated: true)  // back to the start
```

**SwiftUI:** links append **values** to a path; a `navigationDestination` maps each value type to a screen.

```swift
struct ListScreen: View {
    @State private var path: [ShopItem] = []        // the truth

    var body: some View {
        NavigationStack(path: $path) {
            List(items) { item in
                NavigationLink(item.name, value: item)   // tap → path.append(item)
            }
            .navigationDestination(for: ShopItem.self) { item in
                ItemDetailView(item: item)
            }
        }
    }
}

// Pop: just edit the array.
path.removeLast()     // back one
path.removeAll()      // back to the start
```

Things to notice:

- The SwiftUI value must be `Hashable` (so `ShopItem` would need `Hashable` added).
- The destination view is built **lazily**, only when the value is pushed. The old `NavigationLink(destination:)` form built every destination up front, which was a common performance trap.
- For a stack holding **different** types (item → store → settings), use the type-erased `NavigationPath` instead of `[ShopItem]`, and add one `navigationDestination(for:)` per type.

### 5.3 Programmatic navigation and deep links

Say a push notification should open *Item 42's detail, with its history screen on top*.

| | UIKit | SwiftUI |
|---|---|---|
| Jump to a given stack | `nav.setViewControllers([list, detail, history], animated: false)`: you build three VC objects | `path = [.item(42), .history(42)]`: assign a value |
| Where the code lives | Usually a **coordinator** or the scene delegate, because it needs references to the containers | Anywhere that owns `path`, often a router object or (with Redux) the store |
| Switch tab first | `tabBarController.selectedIndex = 1` | `selectedTab = .summary` (bound to `TabView(selection:)`) |
| Save and restore navigation | State restoration APIs (`NSUserActivity`, restoration identifiers); fiddly | `NavigationPath` has a `codable` representation: encode it, save it, decode it on launch |

Because a SwiftUI path is plain data, deep linking means parsing a URL into data. In UIKit, it means writing code that builds objects in the right order.

### 5.4 Modals: presenting and dismissing

**UIKit:** the presenting VC commands the presentation. Dismissal is another command, issued by the presenter or by the presented VC itself.

```swift
let add = UINavigationController(rootViewController: AddItemViewController())
if let sheet = add.sheetPresentationController {
    sheet.detents = [.medium(), .large()]
}
present(add, animated: true)

// later, inside AddItemViewController:
dismiss(animated: true)
```

**SwiftUI:** the sheet is **bound to state**. Non-`nil` means shown and `nil` means hidden, and the framework keeps the two in sync in both directions.

```swift
@State private var editing: ShopItem?          // nil = no sheet

List(items) { item in
    Button(item.name) { editing = item }       // show
}
.sheet(item: $editing) { item in               // ShopItem is Identifiable
    EditItemView(item: item)
        .presentationDetents([.medium, .large])
}

// inside EditItemView:
@Environment(\.dismiss) private var dismiss
Button("Done") { dismiss() }                   // sets `editing` back to nil
```

| Concern | UIKit | SwiftUI |
|---|---|---|
| Block swipe-to-dismiss (unsaved changes) | `isModalInPresentation = true`, plus `presentationControllerDidAttemptToDismiss` delegate | `.interactiveDismissDisabled(hasChanges)` |
| React when user swipes the sheet away | `UIAdaptivePresentationControllerDelegate.presentationControllerDidDismiss` | Nothing extra: the binding is already `nil` |
| Present two things at once | Runtime warning: *"Attempt to present … which is already presenting"* | Same restriction; only one sheet per presenter is shown at a time |

### 5.5 Passing data forward and back

| Direction | UIKit | SwiftUI |
|---|---|---|
| **Forward** (list → detail) | Initializer injection: `ItemDetailViewController(item:)`; with storyboards, set properties in `prepare(for:sender:)` | The pushed value itself, or plain init parameters on the destination view |
| **Back** (detail → list) | Delegate protocol, callback closure (`onSave: (ShopItem) -> Void`), or a notification | A `@Binding` into the parent's state, a closure, or a shared observable model; the parent re-renders by itself |
| **Shared app data** | Pass the model or service object along by hand, or use a singleton | `.environment` / `.environmentObject` makes it available to every screen below |

With Redux, both columns become simpler: no screen hands data to another. Each one reads from the store and dispatches to it (as ShopList's two tabs already do).

### 5.6 Who owns the flow?

- **UIKit:** by default each VC pushes the next one (`navigationController?.push…`), so VCs know about each other and become hard to reuse. The common fix is the **Coordinator** pattern: a plain object owns the `UINavigationController`, VCs report *"user picked item X"* through a delegate or closure, and the coordinator decides what to push.
- **SwiftUI:** the same separation comes almost for free. Views append values, and the type-to-screen mapping sits in one place (`navigationDestination`). Larger apps move `path` into a **router** `ObservableObject` (or `@Observable` class) that is injected through the environment, which acts as a declarative coordinator.

### 5.7 The sync problem: who is right when the user swipes back?

This is the most important practical difference.

- In **UIKit**, the user can pop with the back button or an edge swipe **without going through your code**. If you also keep a model of "the current screen" (a coordinator's child list, or a Redux `route`), it is now **stale**. You must listen to `UINavigationControllerDelegate.navigationController(_:didShow:animated:)` and update your model by hand. Forgetting this is a classic source of leaks and "wrong screen" bugs.
- In **SwiftUI**, the swipe writes through the `path` binding, so your state is updated **automatically**. There is only one truth, so it cannot fall out of sync.

```mermaid
sequenceDiagram
    participant U as User
    participant NC as UINavigationController
    participant M as Your route model
    U->>NC: edge-swipe back
    NC->>NC: pops VC (truth changes)
    Note over M: still says "detail"<br/>unless delegate updates it
    NC-->>M: didShow (only if you implemented it)
```

### 5.8 Pitfalls checklist

| Pitfall | Framework | Fix |
|---|---|---|
| `navigationController` is `nil` | UIKit | The VC isn't inside a `UINavigationController`; embed it, or present it inside one |
| Pushing while another push is animating | UIKit | Wait for the transition to finish, or set `animated: false` for batched changes (`setViewControllers`) |
| Using `NavigationView` in new code | SwiftUI | Deprecated since iOS 16; use `NavigationStack` / `NavigationSplitView` |
| Nested `NavigationStack`s (stack inside a pushed screen) | SwiftUI | One stack per column/tab; pushed screens must not add their own |
| `navigationDestination` placed inside a `List` / lazy container | SwiftUI | Attach it outside lazy containers, on the stack's root content |
| `NavigationLink` in a SwiftUI view hosted inside a **UIKit** `UINavigationController` does nothing | Mixed | No `NavigationStack` is present; either give the hosted view its own stack, or call back to UIKit (a closure that pushes a `UIHostingController`) |
| `TabView` inside a `NavigationStack` | SwiftUI | Invert it: `TabView` at the root, one `NavigationStack` per tab |

### 5.9 Navigation in ShopList, and with Redux

ShopList's [`SceneDelegate`](../sample/ShopList/App/SceneDelegate.swift) uses **UIKit for the outer shell**: a `UITabBarController` whose first tab is a `UINavigationController` (UIKit list) and whose second tab is a `UIHostingController` (SwiftUI summary, which contains its own `NavigationStack`). This "UIKit containers, SwiftUI content" layout is common in apps that are migrating.

To make navigation part of the Redux state (as suggested in [07 — Next steps](../07-next-steps.md)):

```swift
enum Route: Hashable { case itemDetail(ShopItem.ID), history(ShopItem.ID) }

struct AppState { /* … */ var path: [Route] = [] }
enum AppAction { /* … */ case setPath([Route]) }
```

- **SwiftUI:** bind the stack to the store with a dispatching binding (see [5.7](07-connecting-swiftui.md)), for example `NavigationStack(path: store.binding(\.path, send: AppAction.setPath))`. A swipe-back dispatches `.setPath`, with no extra work.
- **UIKit:** `render(state)` must compare `state.path` with `navigationController.viewControllers` and push or pop to match. The `didShow` delegate must **dispatch** `.setPath` when the user swipes back. It works, but it is the same sync work described in §5.7.

**Summary:** UIKit navigation is a set of **commands to containers** that hold the truth. SwiftUI navigation is a **projection of your state**. That is why SwiftUI makes deep links, restoration, and Redux-driven routing easy, while UIKit still offers the most mature and fine-grained control over transitions and containers.

---

## 6. They interoperate — you don't have to pick just one

ShopList itself mixes both. Apple supports bridging in each direction:

```mermaid
flowchart LR
    UK["UIKit app"] -->|"UIHostingController(rootView:)"| SUI["SwiftUI view<br/>inside UIKit"]
    SA["SwiftUI app"] -->|"UIViewRepresentable /<br/>UIViewControllerRepresentable"| UV["UIKit view<br/>inside SwiftUI"]
```

- **SwiftUI inside UIKit:** wrap the view in `UIHostingController` and push or present it like any VC. This is how existing apps adopt SwiftUI one screen at a time.
- **UIKit inside SwiftUI:** conform a type to `UIViewRepresentable` (for a `UIView`) or `UIViewControllerRepresentable` (for a VC), implementing `makeUIView` / `updateUIView`. Use it for things SwiftUI lacks or does poorly (some camera, map, text-editing, and web views).
- **Shared state** across the boundary works best when it lives *outside* both, which is exactly what the Redux store does in ShopList: the UIKit screen subscribes, the SwiftUI screen observes, and both stay in sync.

---

## 7. Which should you use?

| Situation | Lean towards |
|---|---|
| New app, iOS 16/17+ minimum, standard UI | **SwiftUI**, dropping to UIKit for specific gaps |
| Multi-platform (Mac, Watch, Vision Pro) | **SwiftUI** |
| Large existing UIKit code base | **UIKit**, adding new screens in SwiftUI via `UIHostingController` |
| Very complex lists, custom text editing, pixel-exact control, heavy performance tuning | **UIKit** (or a UIKit component wrapped for SwiftUI) |
| Must support old iOS versions | **UIKit** |
| Learning iOS today | Learn **SwiftUI** first, but learn enough **UIKit** to read existing code and to bridge |

Apple's direction is clearly SwiftUI (new APIs such as widgets, Live Activities, and visionOS are SwiftUI-first), but UIKit isn't deprecated and still powers much of the system underneath.

---

## Conclusions

- **UIKit is imperative**: views are long-lived objects, and *you* mutate them when something changes. **SwiftUI is declarative**: views are cheap descriptions of state, and the framework applies the changes.
- That one difference drives the rest: state management (stored properties vs. property wrappers), updates (manual vs. automatic), lifecycle (rich vs. minimal), and the pitfalls you hit (retain cycles vs. ownership mistakes).
- They interoperate through `UIHostingController` and the `Representable` protocols, so a real app can — and often does — use both.
- Redux suits both, for different reasons: in UIKit it **adds** the `UI = f(state)` discipline that the framework lacks; in SwiftUI it **centralises** state that the framework already knows how to render.

---
← [5.7 — Connecting SwiftUI](07-connecting-swiftui.md) · Next → [5.8 — Testing](08-testing.md) · [Concept map](../03-concept-map.md)
