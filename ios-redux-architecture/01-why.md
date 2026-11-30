# Part 1 — Why Redux on iOS

> **Where you are:** Stage 1, the motivation.
> **What you'll know after this file:** the concrete state problems that appear as an iOS app grows, why Model-View-Controller (MVC) and Model-View-ViewModel (MVVM) don't solve them by themselves, and where Redux's ideas come from.

## 1.1 A small app that goes wrong

Picture ShopList without any architecture. It has two screens:

- **List** (UIKit): a table of items; tap to mark one as bought.
- **Summary** (another tab): "2 of 3 left to buy", plus a list of bought items.

The quickest version stores an `items` array in each view controller (VC). When the user taps Milk on the List screen, that VC updates *its* array and reloads its table. The Summary screen still has its old copy. So you add a delegate, or a `NotificationCenter` post, or a shared `ItemsManager` singleton with a callback. Then you add loading from a server, and you need a spinner on both screens. Then saving to disk. Then a "clear bought items" button on Summary that must also update List.

After a few rounds, the code looks like this:

```swift
// ListViewController
func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    items[indexPath.row].isBought.toggle()                 // 1. local copy
    ItemsManager.shared.items = items                      // 2. shared copy
    NotificationCenter.default.post(name: .itemsChanged, object: nil) // 3. tell others
    ItemsManager.shared.save()                             // 4. side effect
    tableView.reloadRows(at: [indexPath], with: .automatic) // 5. update UI
    updateBadge()                                          // 6. derived UI elsewhere
}
```

Every line is a chance to forget something, and the same steps are copied into every place that changes data.

## 1.2 The problems, named

| # | Problem | Symptom in ShopList |
|---|---|---|
| P1 | **Duplicated state** | List and Summary each keep an `items` array; they disagree after a tap |
| P2 | **Changes come from anywhere** | Any VC, a network callback, or a background task can write to `ItemsManager.items` |
| P3 | **Hard to explain a bug** | "Milk shows as bought but the count says 3 left." Which of the 6 writers did that, and in what order? |
| P4 | **Side effects mixed into UI code** | Networking and saving live in `didSelectRowAt`; you can't test the logic without a UI |
| P5 | **Hidden async races** | A slow server response overwrites an item the user added a moment ago |
| P6 | **Derived values drift** | `remainingCount` is stored and updated by hand, so it eventually goes stale |

## 1.3 Why MVC and MVVM don't fix this alone

**MVC** puts the logic in the VC. With several screens, each VC becomes a little owner of the data, which is exactly P1 and P2.

**MVVM** moves logic into view models, which makes screens testable. But each view model usually still *owns* its own state. Two view models that show the same items still need a way to stay in sync, so P1 and P3 remain. MVVM is about how *one screen* is organised; it says nothing about how state is shared *across* screens.

Redux answers that second question: **there is exactly one owner of all the app's state, and one way to change it.**

## 1.4 Where the idea comes from

*Where did Redux come from, and how did it reach iOS?*

```mermaid
flowchart LR
  E["Elm architecture<br/>(Model, Update, View)"] --> R["Redux, 2015<br/>Abramov & Clark (JS)"]
  F["Flux, Facebook 2014<br/>one-way data flow"] --> R
  R --> RS["ReSwift, 2015<br/>Redux in Swift"]
  R --> TCA["TCA, 2020<br/>Point-Free (Swift)"]
  R --> HB["Hand-built stores<br/>(this series)"]
```

- **Flux** (Facebook, 2014) introduced one-way data flow: actions → dispatcher → stores → views.
- **The Elm architecture** showed that UI updates can be written as a pure function: `update : Msg -> Model -> Model`.
- **Redux** (2015) combined the two into a small set of rules with a single store and pure reducers.
- On iOS, **ReSwift** ported Redux almost one-to-one, and **TCA (The Composable Architecture)** grew from the same roots into a larger framework. Many teams also write a small store themselves, which is what the Accenture article does and what this series does.

## 1.5 What Redux gives back

| Problem | Redux's answer |
|---|---|
| P1 Duplicated state | **One store, one state value.** Screens read from it; they don't keep copies |
| P2 Changes from anywhere | **Only `dispatch(action)` can change state**, and only the reducer decides how |
| P3 Hard to explain a bug | Every change is an **action** you can log; the log *is* the history of the app |
| P4 Side effects in UI | Side effects live in **middleware**; reducers and views are pure and testable |
| P5 Async races | Async work finishes by **dispatching another action**, so results are applied in order through the same reducer |
| P6 Derived values drift | Derived values are **selectors**, computed from state and never stored |

The price is more structure: an action for every event, a reducer case for every action, and a store to set up. [Part 7](07-next-steps.md) weighs that price honestly.

---
← [00 — Overview](00-overview.md) · Next → [02 — What](02-what.md)
