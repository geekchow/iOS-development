# 5.5a — Sidebar: Swift Middleware Through a TypeScript Lens

> **Where you are:** a companion to [5.5 — Middleware](05-middleware.md). Redux was born in JavaScript, and ReduxKit's middleware is close to a word-for-word port of Redux's official TypeScript (TS) signature. If you know TS, read the TS version first. What's left in the Swift version is mostly syntax.
> **What you'll know after this file:** how Swift's `Middleware` maps onto TS's `store => next => action`, why the three nested closures are just currying, how `applyMiddleware` and `Store.init` use the same trick to build the chain, what ShopList's three middleware look like in TS, and where the two languages genuinely differ (types, async, memory).
>
> 中文版：[05.5a · 番外：用 TypeScript 类比理解 Swift 的 Middleware](../zh/05-deep-dives/05a-middleware-typescript-analogy.md)

## Abbreviations

| Abbreviation | Full name |
|---|---|
| TS | TypeScript |
| JS | JavaScript |
| API | Application Programming Interface |
| UI | User Interface |
| ARC | Automatic Reference Counting |
| GC | Garbage Collection |
| UUID | Universally Unique Identifier |

---

## 1. The one-sentence analogy

> **Swift middleware is Redux's `store => next => action => { … }`, with `=>` spelled `->` and arrow functions spelled as closures `{ x in … }`.**

If you've used Koa or Express, there's a second analogy: it's the **onion model** of `async (ctx, next) => { before; await next(); after }`, with `ctx` replaced by `action`.

---

## 2. The signature, side by side

**TS (Redux's official signature, slightly simplified):**

```ts
type Dispatch<A> = (action: A) => void;

interface MiddlewareAPI<S, A> {
  getState: () => S;
  dispatch: Dispatch<A>;
}

type Middleware<S, A> =
  (api: MiddlewareAPI<S, A>) =>   // layer 1: the store's capabilities
  (next: Dispatch<A>) =>          // layer 2: the next link in the chain
  Dispatch<A>;                    // layer 3: the function that handles each action
```

**Swift (ReduxKit `Store.swift`):**

```swift
public typealias Dispatch<Action> = (Action) -> Void

public typealias Middleware<State, Action> =
    (_ getState: @escaping () -> State,
     _ dispatch: @escaping Dispatch<Action>)     // layer 1
    -> (_ next: @escaping Dispatch<Action>)      // layer 2
    -> Dispatch<Action>                          // layer 3
```

| Concept | TS | Swift | Notes |
|---|---|---|---|
| Type alias | `type X = …` | `typealias X = …` | Identical |
| Generics | `<S, A>` | `<State, Action>` | Identical |
| Function type | `(a: A) => void` | `(A) -> Void` | `=>` becomes `->`. Labels in a Swift function type are documentation only; callers don't write them |
| Layer-1 parameters | One object `{ getState, dispatch }` | Two separate parameters `getState, dispatch` | Different shape, same content. TS destructures what it needs (`({ getState }) =>`); Swift ignores what it doesn't need with `_` |
| Closure outlives the call | Nothing to declare (any JS function can be stored) | Must write `@escaping` | Swift closure parameters are non-escaping by default. Middleware stores `next` and `dispatch` for later, so it must say so |
| `dispatch` return value | `any` in Redux (redux-thunk returns a Promise) | `Void` | ReduxKit deliberately simplifies: async results always come back as a **new action**, never as a return value |

---

## 3. Three nested layers = currying

TS developers know this one-argument-at-a-time style:

```ts
const add = (a: number) => (b: number) => (c: number) => a + b + c;
add(1)(2)(3); // 6
```

Middleware is three levels of currying, and each level is called at a **different moment**:

| Layer | TS | Swift | Called | Used for |
|---|---|---|---|---|
| 1 | `(api) =>` | `{ getState, dispatch in` | **Once**, when the store is built | Capturing read access to state and the ability to start new actions |
| 2 | `(next) =>` | `{ next in` | **Once**, when the chain is built | Remembering who comes next |
| 3 | `(action) => { … }` | `{ action in … }` | **On every dispatch** | The actual work |

TS stays compact because an arrow function whose body is a single expression can drop `return`. Swift has the same rule: **a single-expression closure can drop `return`**. So the style used in [5.5](05-middleware.md)

```swift
return { getState, _ in
    return { next in
        return { action in
            // …
        }
    }
}
```

can be written almost line for line like the TS:

```swift
// Swift                                         // TS
{ getState, _ in                                 // ({ getState }) =>
    { next in                                    //   next =>
        { action in                              //     action => {
            log("→ \(action)")                   //       log(`→ ${action.type}`);
            next(action)                         //       next(action);
            log("  = \(getState().filter)")      //       log(`  = ${getState().filter}`);
        }                                        //     };
    }
}
```

ReduxKit keeps the explicit `return`s only so that the three layers are easier to see the first time.

---

## 4. Action types: discriminated union vs. enum with associated values

Layer 3 usually starts by asking "is this an action I care about?". Each language uses its most natural tool:

```ts
// TS: a discriminated union, told apart by the `type` field
type AppAction =
  | { type: 'addItem'; id: string; name: string }
  | { type: 'toggleItem'; id: string }
  | { type: 'setFilter'; filter: Filter }
  | { type: 'loadItems' }
  | { type: 'loadSucceeded'; items: ShopItem[] }
  | { type: 'loadFailed'; message: string };

if (action.type !== 'loadItems') return;          // type narrowing
```

```swift
// Swift: an enum with associated values
public enum AppAction: Equatable {
    case addItem(id: UUID, name: String)
    case toggleItem(id: UUID)
    case setFilter(Filter)
    case loadItems
    case loadSucceeded([ShopItem])
    case loadFailed(String)
    // …
}

guard case .loadItems = action else { return }    // pattern matching
```

| TS | Swift |
|---|---|
| `action.type === 'loadItems'` | `case .loadItems = action` (inside `if` / `guard`) |
| Narrow, then read `action.items` | `if case let .loadSucceeded(items) = action` binds the value directly |
| `switch (action.type)` is exhaustive only with a `never` check | `switch action` is **required** by the compiler to be exhaustive |
| A typo (`'loadItem'`) is caught only if the union type is checked | A wrong case name doesn't compile |

(For a line-by-line look at `if case let`, see [5.3a — `filterReducer` explained](03a-filter-reducer-explained.md).)

---

## 5. ShopList's three middleware, TS and Swift side by side

### 5.1 Logging: before and after `next`

```ts
// TS
const loggingMiddleware =
  (log: (s: string) => void = console.log): Middleware<AppState, AppAction> =>
  ({ getState }) => next => action => {
    log(`→ ${action.type}`);
    next(action);                                  // the reducer runs in here
    const s = getState();
    log(`  = ${s.list.items.length} items, filter: ${s.filter}`);
  };
```

```swift
// Swift
public func loggingMiddleware(
    log: @escaping (String) -> Void = { print($0) }
) -> Middleware<AppState, AppAction> {
    return { getState, _ in
        return { next in
            return { action in
                log("→ \(action)")
                next(action)                       // the reducer runs in here
                let state = getState()
                log("  = \(state.list.items.count) items, \(state.remainingCount) to buy, filter: \(state.filter.rawValue)")
            }
        }
    }
}
```

In both languages, the outer factory function (taking `log`) is **dependency injection**, so a test can pass in a function that collects the lines. `console.log` corresponds to `print`.

### 5.2 API: turning one action into an async round trip

```ts
// TS
const apiMiddleware =
  (service: ShopListService): Middleware<AppState, AppAction> =>
  ({ dispatch }) => next => action => {
    next(action);                                  // let the reducer set isLoading = true
    if (action.type !== 'loadItems') return;
    (async () => {                                 // fire and forget
      try {
        const items = await service.fetchItems();
        dispatch({ type: 'loadSucceeded', items });
      } catch (e) {
        dispatch({ type: 'loadFailed', message: String(e) });
      }
    })();
  };
```

```swift
// Swift
public func apiMiddleware(service: ShopListService) -> Middleware<AppState, AppAction> {
    return { _, dispatch in
        return { next in
            return { action in
                next(action)                       // let the reducer set isLoading = true
                guard case .loadItems = action else { return }
                Task { @MainActor in               // fire and forget
                    do {
                        let items = try await service.fetchItems()
                        dispatch(.loadSucceeded(items))
                    } catch {
                        dispatch(.loadFailed(error.localizedDescription))
                    }
                }
            }
        }
    }
}
```

| TS | Swift | Notes |
|---|---|---|
| Immediately invoked `(async () => { … })()` | `Task { … }` | Both start an async job without waiting for it, so `dispatch` returns at once and the UI stays responsive |
| `try { await … } catch (e)` | `do { try await … } catch` | Swift requires `try` in front of every call that can throw |
| Nothing extra (JS runs on a single-threaded event loop; callbacks are always on the main thread) | `@MainActor` | A Swift `Task` may run on a background thread. ReduxKit's `Store` is `@MainActor`, so the follow-up `dispatch` must hop back to the main actor, or it **won't compile** |
| `ShopListService` is an `interface` | `ShopListService` is a `protocol` | Either way, tests inject a fake |

**The key idea is the same:** the result doesn't come back as `dispatch`'s return value. It comes back as a **new action** (`loadSucceeded` / `loadFailed`) that re-enters at the top of the chain.

### 5.3 Persistence: reacting to *changes*, not to actions

```ts
// TS
const persistenceMiddleware =
  (service: ShopListService): Middleware<AppState, AppAction> =>
  ({ getState }) => next => action => {
    const before = getState().list.items;
    next(action);
    const after = getState().list.items;
    if (action.type === 'loadSucceeded') return;   // don't write back what we just read
    if (after === before) return;                  // reference equality: same array, no change
    service.save(after).catch(() => {});           // fire and forget, ignore errors
  };
```

```swift
// Swift
public func persistenceMiddleware(service: ShopListService) -> Middleware<AppState, AppAction> {
    return { getState, _ in
        return { next in
            return { action in
                let before = getState().list.items
                next(action)
                let after = getState().list.items
                if case .loadSucceeded = action { return }   // don't write back what we just read
                guard after != before else { return }        // value equality: compares elements
                Task { try? await service.save(after) }      // fire and forget, ignore errors
            }
        }
    }
}
```

This middleware shows the languages' differences most clearly:

- **TS uses `===` (reference equality).** That only works because of the Redux convention that state is immutable: a change means a new array. If someone breaks the convention and calls `push` in place, `===` is still `true` and the save is skipped. The convention is enforced only by discipline or by a library such as Immer.
- **Swift uses `!=` (value equality).** `[ShopItem]` is a value type and `ShopItem` is `Equatable`, so the **contents** are compared. `before` is an independent copy (copy-on-write) that nobody else can change in place. Immutability is guaranteed by the **language**, not by convention.
- `try?` corresponds to `.catch(() => {})`: if it fails, ignore it.

---

## 6. Building the chain: `applyMiddleware` vs. `Store.init`

This is where the two sides are **most** alike, down to the trick they use.

```ts
// TS: a minimal createStore + applyMiddleware
function createStore<S, A>(
  reducer: (s: S, a: A) => S,
  initialState: S,
  middlewares: Middleware<S, A>[] = [],
) {
  let state = initialState;
  const listeners = new Set<(s: S) => void>();

  // Innermost step: actually run the reducer
  const reduce: Dispatch<A> = action => {
    state = reducer(state, action);
    listeners.forEach(l => l(state));
  };

  let dispatch: Dispatch<A> = () => { throw new Error('still building'); };

  const api: MiddlewareAPI<S, A> = {
    getState: () => state,
    dispatch: action => dispatch(action),   // ← late binding: looks up the final dispatch when called
  };

  // Wrap right to left, so middlewares[0] is outermost
  dispatch = middlewares.reduceRight((next, mw) => mw(api)(next), reduce);

  return { getState: api.getState, dispatch: (a: A) => dispatch(a) };
}
```

```swift
// Swift: ReduxKit Store.init
let reduce: Dispatch<Action> = { [unowned self] action in
    self.reduce(action)
}

self.dispatchFunction = middleware.reversed().reduce(reduce) { next, middleware in
    middleware(
        { [unowned self] in self.state },                    // getState
        { [unowned self] action in self.dispatch(action) }   // ← the same late binding
    )(next)
}
```

| Step | TS | Swift |
|---|---|---|
| Innermost link | `reduce` closure | `reduce` closure |
| Fold right to left | `arr.reduceRight(f, init)` | `arr.reversed().reduce(init, f)` |
| Each step | `mw(api)(next)` | `middleware(getState, dispatch)(next)` |
| The `dispatch` handed to middleware | `action => dispatch(action)`: reads the variable at call time | `{ action in self.dispatch(action) }`: goes through `self` at call time |
| Capturing the store | Captured directly; GC cleans up | `[unowned self]` avoids a store → closure → store cycle (ARC doesn't break cycles by itself) |

**Why must `dispatch` be late-bound?** While the chain is being built, the final `dispatch` doesn't exist yet, because it's the *result* of the building. So middleware can't be given "the current dispatch". It gets a tiny function that *looks up the real dispatch when called*. That way, when `apiMiddleware` later calls `dispatch(.loadSucceeded)`, the action enters at the **top** of the chain and passes through logging → api → persistence → reducer again. Both languages use exactly this trick.

### The onion model

With `[logging, api, persistence]` assembled, one dispatch runs in this order:

```mermaid
sequenceDiagram
    participant D as dispatch
    participant L as logging
    participant A as api
    participant P as persistence
    participant R as reducer
    D->>L: action
    Note over L: before: log("→ action")
    L->>A: next(action)
    A->>P: next(action)
    Note over P: before: remember items
    P->>R: next(action)
    R-->>P: state updated
    Note over P: after: compare and save
    P-->>A: return
    Note over A: after: if loadItems,<br/>start Task
    A-->>L: return
    Note over L: after: log new state
```

That's exactly Koa's onion model:

```ts
// Koa: before → await next() → after
app.use(async (ctx, next) => {
  console.log('→', ctx.path);
  await next();
  console.log('=', ctx.status);
});
```

The only difference is that `next` in Redux and ReduxKit is **synchronous**: the reducer is a pure function and finishes immediately, so there's no `await next()`. Async work is started as a separate job (`async () => {}` / `Task {}`) after `next` returns.

---

## 7. The real differences, summarised

| Dimension | TS (Redux) | Swift (ReduxKit) |
|---|---|---|
| Signature shape | `api => next => action` | `(getState, dispatch) -> next -> action`: the same shape |
| Action type | Discriminated union + `type` string | `enum` + associated values; exhaustiveness enforced by the compiler |
| Immutable state | Convention (or Immer); `===` detects change | Guaranteed by value types; `==` detects change |
| Async | Promises / `async`, single-threaded event loop | `Task` + `async/await`; `@MainActor` required to get back to the main thread |
| Closure lifetime | Store anything; GC cleans up | Stored closures need `@escaping`; capturing `self` needs `[weak self]` / `[unowned self]` thinking (ARC) |
| `dispatch` return value | Can return a value (redux-thunk returns a Promise; tests can `await store.dispatch(…)`) | `Void`; tests assert on the follow-up action or the resulting state |
| Thunks (actions that are functions) | redux-thunk: `dispatch(async (dispatch) => …)` | Would need `case run((Dispatch) async -> Void)` in the enum, and that case can't be synthesised as `Equatable`. ReduxKit doesn't do this; middleware reacts to plain actions instead |
| Ecosystem | redux-logger, redux-thunk, redux-saga, RTK Query, … | Write your own (a dozen lines each), or use ReSwift or TCA |

---

## 8. Common mistakes: identical in both languages

| Mistake | TS | Swift | Effect |
|---|---|---|---|
| Forgetting `next` | No `next(action)` | No `next(action)` | The action silently disappears; the UI never updates |
| Calling `next` twice | `next(action); next(action);` | Same | The reducer runs twice: items are added twice |
| `dispatch` instead of `next` for the **same** action | `dispatch(action)` | `dispatch(action)` | It re-enters at the top: infinite loop |
| Mutating state inside middleware | `getState().list.items.push(x)` | Doesn't compile: `getState()` returns a copy of a value | TS silently breaks immutability; Swift makes it impossible |

The last row sums up the whole comparison: **the design is the same, but Swift turns many of the rules that TS enforces by convention into rules the compiler enforces.**

---

## Conclusions

- Swift's `Middleware` is Redux's `store => next => action`. The three nested closures are three levels of currying, called when the store is built, when the chain is built, and on every dispatch.
- Building the chain (`reduceRight` ↔ `reversed().reduce`) and handing middleware a late-bound `dispatch` is the same trick in both languages. The execution order is Koa's onion model.
- All three ShopList middleware translate line by line into TS. Logging prints around `next`. API starts a fire-and-forget async job after `next` and reports back with a new action. Persistence compares state before and after `next`.
- The real differences are in the languages: `enum` instead of `type` strings, value types and `==` instead of an immutability convention and `===`, `@MainActor` instead of JS's built-in single thread, and `@escaping` / `[unowned self]` as the memory questions ARC makes you answer.

---
← [5.5 — Middleware](05-middleware.md) · Next → [5.5b — Sidebar: Why middleware, not effects?](05a-middleware-vs-effects.md) · [Concept map](../03-concept-map.md)
