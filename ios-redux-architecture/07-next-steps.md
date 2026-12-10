# Part 7 — Pitfalls, Trade-offs & Next Steps

> **Where you are:** the practical appendix.
> **What you'll know after this file:** where each kind of code goes, the common mistakes, performance limits and fixes, the honest pros and cons, when to choose ReSwift or TCA instead, and exercises with ShopList.

## 7.1 Where does this code go?

| I want to… | Put it in |
|---|---|
| Describe what the app knows | `AppState` (a slice per feature) |
| Describe something that happened | A case of `AppAction` |
| Generate an ID, read the date | An action creator, before `dispatch` |
| Decide how data changes, validate input | A reducer |
| Compute a count, a filtered list, a display string | A selector (computed property on state) |
| Call a server, save, track analytics | Middleware (dispatch the result as a new action) |
| Show data in UIKit | `render(_ state:)` in a VC, called from `subscribe` |
| Show data in SwiftUI | `body`, reading `store.state` |
| Handle a tap | `store.dispatch(…)` in the handler, and nothing else |
| Keep in-progress text, scroll offset | Local view state (`@State`, a VC property) |

## 7.2 Common pitfalls

| Pitfall | Symptom | Fix |
|---|---|---|
| Updating the UI in a tap handler as well as through state | UI and state disagree | Only dispatch; let `render` update the UI |
| Side effects in a reducer | Duplicate network calls in tests; can't replay | Move them to middleware |
| `UUID()` / `Date()` in a reducer | Non-deterministic tests | Action creators |
| Subscription not stored | Screen renders once, never updates | `subscription = store.subscribe…` |
| Strong `self` in `subscribe` | VC leaks, keeps rendering | `[weak self]` |
| `setSomething` actions everywhere | Logic in views; Redux becomes a global variable | Name actions after events |
| Middleware calls `dispatch` with the same action | Infinite loop | Use `next(action)` |
| Async result overwrites newer user edits | Items disappear, and a save made mid-load overwrites server data (see [Part 6](06-walkthrough.md)) | Merge in the reducer, ignore stale responses, or don't persist before the first load |
| Everything in the store, even text field drafts | An action per keystroke, slow and noisy | Keep ephemeral UI state local |

## 7.3 Local vs. global state
Not everything belongs in the store. A useful test is **"Would I want this in a bug report?"**:

| Global (store) | Local (view) |
|---|---|
| Items, user, cart, settings | Text being typed (until submitted) |
| Loading/error status other screens show | Is this disclosure group expanded? |
| Selected filter (if it should survive navigation) | Scroll position, focus, animation progress |

## 7.4 Performance
Every action runs the whole reducer, notifies every subscriber, and invalidates every observing SwiftUI view. That's fine for hundreds of actions per second with modest state. Problems appear with very large state, very frequent actions (dragging, typing, timers), or many subscribers.

| Problem | Fix |
|---|---|
| Subscribers doing work for unrelated changes | `store.subscribe(select: \.slice)` skips repeats ([5.6](05-deep-dives/06-connecting-uikit.md)) |
| `reloadData()` on every action | Compare first; use diffable data sources |
| Every SwiftUI view re-evaluating | Pass values down, or use scoped view stores ([5.7](05-deep-dives/07-connecting-swiftui.md)) |
| Expensive selectors (sorting 10k items) on every render | Memoise: cache the result keyed by the input slice |
| An action per drag frame | Keep gesture state local; dispatch once on `.ended` |
| Huge arrays copied | Copy-on-write makes copies cheap until mutation; for very large collections, store a dictionary keyed by ID |

## 7.5 Pros and cons, honestly
The Accenture article ends cautiously: Redux isn't a common approach on iOS, it can be useful in some respects, but it isn't clearly the best option. Other write-ups (such as [Swiftly Tech's pros and cons](https://medium.com/swiftly-tech/introduction-of-redux-architecture-for-ios-pros-and-cons-efa93287f0bf)) agree. Here's the balance as ShopList shows it:

| ✅ Pros | ❌ Cons |
|---|---|
| One source of truth: screens can't disagree | More code: a new feature needs state + actions + reducer cases + UI |
| Every change is logged and replayable | Less familiar to iOS developers than MVC/MVVM; fewer resources |
| Reducers and selectors are trivially testable | Global updates cost performance unless you add selection |
| Side effects are isolated in middleware | Async flows split across several actions can feel indirect |
| Works with UIKit and SwiftUI at once | Easy to overuse (everything in the store) |
| No dependency needed (~120 lines) | A hand-built store lacks the tooling of TCA (dependency injection, exhaustive test store, navigation) |

## 7.6 When to use it (and when not to)

*Should this app use Redux?*

```mermaid
flowchart TD
  Q1{"Do several screens<br/>share and edit<br/>the same data?"} -- No --> MVVM["MVVM / plain SwiftUI<br/>is enough"]
  Q1 -- Yes --> Q2{"Are bugs about<br/>'how did we get<br/>into this state'?"}
  Q2 -- No --> Shared["A shared observable model<br/>may be enough"]
  Q2 -- Yes --> Q3{"Mostly SwiftUI,<br/>large team,<br/>OK with a framework?"}
  Q3 -- Yes --> TCA["TCA"]
  Q3 -- No --> Q4{"Want to own<br/>every line?"}
  Q4 -- Yes --> Hand["Hand-built store<br/>(this series)"]
  Q4 -- No --> RS["ReSwift"]
```

## 7.7 Going further
| Topic | Idea |
|---|---|
| **ReSwift** | Swap ReduxKit for ReSwift: `Store<AppState>(reducer:state:middleware:)`, actions conform to `Action`, VCs conform to `StoreSubscriber` |
| **TCA** | Reimplement ShopList as a TCA feature: `@Reducer struct ShopList`, `Effect.run` instead of middleware (see [5.5b](05-deep-dives/05a-middleware-vs-effects.md)), `TestStore` for exhaustive tests |
| **Time travel** | Record `(action, state)` pairs in a debug middleware and add a slider to jump between them |
| **Persistence on launch** | Encode `AppState` (make it `Codable`) on background, decode as `initialState` |
| **Navigation in state** | Add `var route: Route?` and let the root VC/`NavigationStack` render it |
| **Concurrency** | Turn on Swift 6 language mode and make `Middleware` explicitly `@MainActor`/`Sendable` |

## 7.8 Exercises with ShopList
1. Add `case renameItem(id: UUID, name: String)`. Note that `persistenceMiddleware` saves renames without any change.
2. Fix the load-vs-add race from [Part 6](06-walkthrough.md) by merging items in `.loadSucceeded`. Write the test first.
3. Write an analytics middleware that counts `.toggleItem` actions, and test it.
4. Add a filter `Picker` to `SummaryView` using `store.binding(\.filter, send: AppAction.setFilter)`. Watch the UIKit segmented control follow it.
5. Make `FakeShopListService` fail randomly and show `errorMessage` on both tabs.
6. Replace `reloadData()` with a diffable data source so toggles animate.

---
← [06 — Walkthrough](06-walkthrough.md) · [Back to the overview](00-overview.md)
