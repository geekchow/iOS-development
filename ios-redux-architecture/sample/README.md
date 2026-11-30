# ShopList & ReduxKit: the sample code

The running example for the [Redux on iOS series](../00-overview.md): a hand-built Redux library, a shopping-list domain built on it, and an iOS app that connects one store to both a UIKit screen and a SwiftUI screen.

## What it shows

| Piece | What you learn |
|---|---|
| **ReduxKit** `Store` | `dispatch`, the middleware chain, subscriptions, `@MainActor`, `ObservableObject` ([5.4](../05-deep-dives/04-store.md)) |
| **ShopListCore** state, actions, reducers | Value-type state, enum actions, pure reducers, selectors ([5.1](../05-deep-dives/01-state.md)–[5.3](../05-deep-dives/03-reducers.md)) |
| **ShopListCore** middleware | Logging, async API (Application Programming Interface) calls, persistence ([5.5](../05-deep-dives/05-middleware.md)) |
| **List** tab (UIKit) | `subscribe` → `render`, gestures → `dispatch` ([5.6](../05-deep-dives/06-connecting-uikit.md)) |
| **Summary** tab (SwiftUI) | `@EnvironmentObject` store, dispatching buttons ([5.7](../05-deep-dives/07-connecting-swiftui.md)) |
| Tests | Reducers, store, middleware order, async loading ([5.8](../05-deep-dives/08-testing.md)) |

## Files

```
sample/
├── project.yml                         # XcodeGen spec for the iOS app
├── ReduxKit/                           # Swift package (builds and tests on macOS)
│   ├── Package.swift
│   ├── Sources/ReduxKit/               # the library
│   │   ├── Store.swift                 # Reducer, Dispatch, Middleware, Store, Subscription
│   │   ├── CombineReducers.swift       # combineReducers, pullback
│   │   └── Store+Select.swift          # subscribe(select:), SwiftUI binding(_:send:)
│   ├── Sources/ShopListCore/           # the app's domain, no UI imports
│   │   ├── State.swift                 # AppState, ListState, ShopItem, Filter
│   │   ├── Actions.swift               # AppAction + action creator .add(_:)
│   │   ├── Reducers.swift              # listReducer, filterReducer, appReducer
│   │   ├── Selectors.swift             # visibleItems, remainingCount, progress
│   │   ├── Service.swift               # ShopListService protocol + FakeShopListService
│   │   └── Middleware.swift            # logging, api, persistence, makeShopListStore
│   └── Tests/ShopListCoreTests/        # 15 tests
└── ShopList/                           # iOS app target
    ├── App/AppDelegate.swift
    ├── App/SceneDelegate.swift         # creates the one store, builds the tabs
    ├── UIKit/ShopListViewController.swift
    └── SwiftUI/SummaryView.swift
```

## Run the tests (no simulator needed)

```bash
cd ReduxKit
swift test
```

## Run the app

```bash
brew install xcodegen
cd sample
xcodegen generate
open ShopList.xcodeproj
```

Pick an iPhone simulator and run. Watch the Xcode console: the logging middleware prints every action and the resulting state.

Things to try:
1. Tap rows on **List**, then switch to **Summary**: the counts are already up to date.
2. Tap **Clear bought items** on Summary, then go back to List.
3. Tap **Reload from server** and switch tabs during the 0.8 s delay: both show the loading state.
4. Relaunch, then add an item *before* the first load finishes: it disappears when the response arrives, and the save it triggered has already overwritten the fake server's list (the race discussed in [Part 6](../06-walkthrough.md)).

Requirements: Xcode 15+ (verified with Xcode 26 / Swift 6.2), iOS 16+.
