# Redux on iOS: An Implementation Series

> **Where you are:** the front door of a series on building the Redux architecture into an iOS app yourself, in Swift, without a third-party library.
> **What you'll know after this file:** the map of the whole territory, the reading order, and the sample app (ShopList) that every article refers back to.

Redux was created in 2015 by Dan Abramov and Andrew Clark as a JavaScript (JS) library, and it is mostly known from React on the web. The Accenture iX Turkey article [*Redux Architecture in iOS Applications*](https://medium.com/accenture-ix-turkey/redux-architecture-in-ios-applications-ed7fa1b418ff) shows that the same idea fits iOS: **user actions go to a store, a reducer produces the new state, and the views are notified to refresh.** It builds a small Redux library by hand and ends with a cautious verdict: Redux isn't common on iOS, it helps in some ways, and it isn't clearly the best choice for every app.

This series takes that outline and goes deeper. It builds the library line by line, connects it to **both UIKit and SwiftUI**, handles networking and persistence through middleware, tests every layer, and ends with an honest look at when you *should not* use it.

## Abbreviations

| Abbreviation | Full name |
|---|---|
| UI | User Interface |
| VC | View Controller |
| MVC | Model-View-Controller |
| MVVM | Model-View-ViewModel |
| API | Application Programming Interface |
| UDF | Unidirectional Data Flow |
| TCA | The Composable Architecture (Point-Free's Swift library) |
| SPM | Swift Package Manager |
| JS | JavaScript |

## The series

| # | Article | Question it answers |
|---|---|---|
| 1 | [Why Redux on iOS](01-why.md) | What goes wrong with state in a typical iOS app? |
| 2 | [What Redux is (and isn't)](02-what.md) | What are the rules, and how is it different from MVC and MVVM? |
| 3 | [The concept map](03-concept-map.md) | State, Action, Reducer, Store, Middleware, Subscriber, Selector: who owns what? |
| 4 | [The running example: ShopList](04-running-example.md) | What does one real session look like? |
| 5.1 | [State: one value for the whole app](05-deep-dives/01-state.md) | How do I model app state as a Swift value? |
| 5.2 | [Actions: everything that can happen](05-deep-dives/02-actions.md) | Why an `enum`, and where do IDs and timestamps come from? |
| 5.3 | [Reducers: pure state transitions](05-deep-dives/03-reducers.md) | How do I write, split, and combine reducers? |
| 5.3a | [Sidebar: `filterReducer` explained](05-deep-dives/03a-filter-reducer-explained.md) | What does each line of a slice reducer do, and where does `filter` come from? |
| 5.4 | [The Store: building it from scratch](05-deep-dives/04-store.md) | What exactly does `dispatch` do, and how do subscriptions work? |
| 5.5 | [Middleware: side effects and async](05-deep-dives/05-middleware.md) | Where do network calls, logging, and saving go? |
| 5.5a | [Sidebar: Swift middleware through a TypeScript lens](05-deep-dives/05a-middleware-typescript-analogy.md) | If I know Redux in TypeScript, how does the Swift middleware map onto it? |
| 5.5b | [Sidebar: Why middleware, not effects?](05-deep-dives/05a-middleware-vs-effects.md) | Why not return effects from the reducer, as Elm and TCA do? |
| 5.6 | [Connecting UIKit](05-deep-dives/06-connecting-uikit.md) | How does a view controller subscribe, render, and dispatch? |
| 5.7 | [Connecting SwiftUI](05-deep-dives/07-connecting-swiftui.md) | How does the same store drive SwiftUI views? |
| 5.7a | [Sidebar: UIKit vs. SwiftUI](05-deep-dives/07a-uikit-vs-swiftui.md) | How do the two UI frameworks differ, and when do I use which? |
| 5.8 | [Testing a Redux app](05-deep-dives/08-testing.md) | How do I test reducers, middleware, and the store? |
| 6 | [Full walkthrough](06-walkthrough.md) | One tap, traced through every layer at full depth |
| 7 | [Pitfalls, trade-offs & next steps](07-next-steps.md) | Common mistakes, performance, ReSwift and TCA, and when not to use Redux |

**Interactive demo:** [`demo/redux-flow.html`](demo/redux-flow.html) lets you dispatch ShopList actions and watch each one pass through the middleware, the reducer, the new state, and both subscribed screens, step by step. Open it in a browser (on GitHub, download it first, since GitHub shows HTML as source).

**Sample code:** [`sample/`](sample/README.md) contains:
- **ReduxKit**, a Swift package with the hand-built Redux library (about 120 lines of code) and the ShopList domain logic, plus 15 tests (`swift test`).
- **ShopList**, an iOS app with a UIKit list screen and a SwiftUI summary screen that share **one** store.

## The whole territory, in one picture

*What are the pieces of Redux on iOS, and how do they group?*

```mermaid
mindmap
  root((Redux on iOS))
    Problems it solves
      State scattered across VCs
      Screens out of sync
      Hard-to-trace bugs
      Side effects mixed into UI code
    Three principles
      Single source of truth
      State is read-only
      Changes are pure functions
    Building blocks
      State
        one Swift struct
      Action
        enum of events
      Reducer
        state plus action gives new state
      Store
        holds state, dispatches, notifies
      Middleware
        logging, network, saving
      Selector
        derived values
    Connecting views
      UIKit subscribe and render
      SwiftUI ObservableObject
    Running example
      ShopList shopping list
      UIKit list tab
      SwiftUI summary tab
      Fake server with delay
    Trade-offs
      Boilerplate
      Performance of global updates
      ReSwift and TCA
```

## The core idea in one paragraph

All of the app's data lives in **one value**, the **state**, held by **one object**, the **store**. Views never change that data. They **dispatch actions**, which are plain descriptions of what happened ("the user toggled Milk"). The store first passes each action through a chain of **middleware**, which may log it, call a server, or save to disk, and then gives it to the **reducer**, a pure function that computes the next state from the current state and the action. The store then notifies every **subscriber**, and each view re-renders itself from the new state. Data moves in one direction only, **view → action → middleware → reducer → state → view**, so every change has a single entry point you can log, replay, and test.

```mermaid
flowchart LR
  V["View<br/>(UIKit or SwiftUI)"] -- "dispatch(action)" --> M["Middleware chain<br/>(log, network, save)"]
  M -- "next(action)" --> R["Reducer<br/>(pure function)"]
  R -- "new state" --> S[("Store.state")]
  S -- "notify subscribers" --> V
  M -. "async result:<br/>dispatch(another action)" .-> M
```

## Sources

- Accenture iX Turkey, [*Redux Architecture in iOS Applications*](https://medium.com/accenture-ix-turkey/redux-architecture-in-ios-applications-ed7fa1b418ff) (the starting point for this series)
- [Redux documentation: Core Concepts and the Three Principles](https://redux.js.org/understanding/thinking-in-redux/three-principles)
- Kodeco, [*Advanced iOS App Architecture*, Chapter 6: Redux](https://www.kodeco.com/books/advanced-ios-app-architecture/v3.0/chapters/6-architecture-redux)
- [ReSwift](https://github.com/ReSwift/ReSwift), the best-known Swift Redux library
- [Introduction of Redux architecture for iOS: Pros and cons](https://medium.com/swiftly-tech/introduction-of-redux-architecture-for-ios-pros-and-cons-efa93287f0bf)

---
Next → [01 — Why](01-why.md)
