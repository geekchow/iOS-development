# 05.5a · 番外：用 TypeScript 类比理解 Swift 的 Middleware

> 配套正文：[5.5 — Middleware: Side Effects and Async](../../05-deep-dives/05-middleware.md)（英文）
>
> 英文版：[5.5a — Sidebar: Swift Middleware Through a TypeScript Lens](../../05-deep-dives/05a-middleware-typescript-analogy.md)
>
> **你在哪里：**5.5 Middleware 的配套番外。Redux 诞生于 JavaScript 世界，ReduxKit 的 middleware 几乎是 Redux 官方 TypeScript 签名的逐字移植。如果你熟悉 TypeScript（TS），先看懂 TS 版，再看 Swift 版，就只剩下语法差异。
> **读完本篇你会知道：**Swift 的 `Middleware` 签名和 TS 的 `store => next => action` 如何一一对应；三层嵌套闭包为什么就是柯里化；`applyMiddleware` 与 `Store.init` 如何用同一个技巧把链条拼起来；ShopList 的三个 middleware 用 TS 写出来是什么样子；以及两种语言在类型、异步和内存管理上真正不同的地方。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| TS | TypeScript | TypeScript（带类型的 JavaScript） |
| JS | JavaScript | JavaScript 脚本语言 |
| API | Application Programming Interface | 应用程序编程接口 |
| UI | User Interface | 用户界面 |
| ARC | Automatic Reference Counting | 自动引用计数 |
| GC | Garbage Collection | 垃圾回收 |
| UUID | Universally Unique Identifier | 通用唯一标识符 |

---

## 1. 一句话类比

> **Swift 的 middleware 就是 Redux 的 `store => next => action => { … }`，只是把 `=>` 换成了 `->`，把箭头函数换成了闭包 `{ x in … }`。**

如果你写过 Koa 或 Express，还可以再加一句：它就是 `async (ctx, next) => { 前置逻辑; await next(); 后置逻辑 }` 的**洋葱模型**，只不过 `ctx` 换成了 `action`。

---

## 2. 签名逐项对照

**TS（Redux 官方签名，略作简化）：**

```ts
type Dispatch<A> = (action: A) => void;

interface MiddlewareAPI<S, A> {
  getState: () => S;
  dispatch: Dispatch<A>;
}

type Middleware<S, A> =
  (api: MiddlewareAPI<S, A>) =>   // 第 1 层：拿到 store 的能力
  (next: Dispatch<A>) =>          // 第 2 层：拿到链条的"下一环"
  Dispatch<A>;                    // 第 3 层：真正处理 action 的函数
```

**Swift（ReduxKit `Store.swift`）：**

```swift
public typealias Dispatch<Action> = (Action) -> Void

public typealias Middleware<State, Action> =
    (_ getState: @escaping () -> State,
     _ dispatch: @escaping Dispatch<Action>)     // 第 1 层
    -> (_ next: @escaping Dispatch<Action>)      // 第 2 层
    -> Dispatch<Action>                          // 第 3 层
```

| 概念 | TS | Swift | 说明 |
|---|---|---|---|
| 类型别名 | `type X = …` | `typealias X = …` | 完全等价 |
| 泛型 | `<S, A>` | `<State, Action>` | 完全等价 |
| 函数类型 | `(a: A) => void` | `(A) -> Void` | `=>` 对应 `->`；Swift 函数类型里的参数标签只是文档，调用时不写 |
| 第 1 层参数 | 一个对象 `{ getState, dispatch }` | 两个独立参数 `getState, dispatch` | 写法不同，内容相同；TS 习惯用解构 `({ getState }) =>` 只取需要的，Swift 用 `_` 忽略不需要的 |
| 闭包会"逃逸" | 无需声明（JS 函数都能被随意保存） | 必须写 `@escaping` | Swift 默认闭包不能活过调用它的函数；middleware 要把 `next`、`dispatch` 存下来以后再用，所以要显式标注 |
| `dispatch` 返回值 | Redux 里是 `any`（redux-thunk 会返回 Promise） | `Void` | ReduxKit 有意简化：异步结果一律以**新 action** 的形式回来，而不是返回值 |

---

## 3. 三层嵌套 = 柯里化（currying）

TS 程序员很熟悉这种"一个参数接一个参数"的写法：

```ts
const add = (a: number) => (b: number) => (c: number) => a + b + c;
add(1)(2)(3); // 6
```

middleware 就是三层柯里化，每一层在**不同的时刻**被调用：

| 层 | TS | Swift | 什么时候调用 | 用来做什么 |
|---|---|---|---|---|
| 1 | `(api) =>` | `{ getState, dispatch in` | 创建 store 时，**一次** | 捕获读取状态、派发新 action 的能力 |
| 2 | `(next) =>` | `{ next in` | 拼装链条时，**一次** | 记住"下一环"是谁 |
| 3 | `(action) => { … }` | `{ action in … }` | **每次 dispatch** | 真正的工作 |

TS 写起来很紧凑，是因为箭头函数体只有一个表达式时可以省略 `return`。Swift 也一样：**单表达式闭包可以省略 `return`**。所以正文里的写法

```swift
return { getState, _ in
    return { next in
        return { action in
            // …
        }
    }
}
```

完全可以写成和 TS 几乎同形的样子：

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

ReduxKit 正文保留显式的 `return`，只是为了让三层结构在初学时更容易看清。

---

## 4. Action 的类型：判别联合 vs 带关联值的枚举

middleware 的第 3 层经常要判断"这是不是我关心的 action"。两种语言用各自最地道的工具来做：

```ts
// TS：判别联合（discriminated union），用 `type` 字段区分
type AppAction =
  | { type: 'addItem'; id: string; name: string }
  | { type: 'toggleItem'; id: string }
  | { type: 'setFilter'; filter: Filter }
  | { type: 'loadItems' }
  | { type: 'loadSucceeded'; items: ShopItem[] }
  | { type: 'loadFailed'; message: string };

if (action.type !== 'loadItems') return;          // 类型收窄（narrowing）
```

```swift
// Swift：带关联值的 enum
public enum AppAction: Equatable {
    case addItem(id: UUID, name: String)
    case toggleItem(id: UUID)
    case setFilter(Filter)
    case loadItems
    case loadSucceeded([ShopItem])
    case loadFailed(String)
    // …
}

guard case .loadItems = action else { return }    // 模式匹配
```

| TS | Swift |
|---|---|
| `action.type === 'loadItems'` | `case .loadItems = action`（用在 `if` / `guard` 里） |
| 收窄后读取 `action.items` | `if case let .loadSucceeded(items) = action` 直接把值绑定出来 |
| `switch (action.type)` 加 `never` 检查才能保证穷尽 | `switch action` 由编译器**强制**穷尽 |
| 字符串拼错（`'loadItem'`）要靠类型检查兜底 | 写错 case 名直接编译失败 |

（`if case let` 的逐行讲解见 [5.3a · `filterReducer` 逐行解析（英文）](../../05-deep-dives/03a-filter-reducer-explained.md)。）

---

## 5. ShopList 的三个 middleware：TS 与 Swift 并排

### 5.1 日志：在 `next` 的前后各做一次

```ts
// TS
const loggingMiddleware =
  (log: (s: string) => void = console.log): Middleware<AppState, AppAction> =>
  ({ getState }) => next => action => {
    log(`→ ${action.type}`);
    next(action);                                  // reducer 在这里面执行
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
                next(action)                       // reducer 在这里面执行
                let state = getState()
                log("  = \(state.list.items.count) items, \(state.remainingCount) to buy, filter: \(state.filter.rawValue)")
            }
        }
    }
}
```

对应关系：外层的"工厂函数"（接收 `log` 参数）在两种语言里都一样，都是**依赖注入**，方便测试时传入一个收集日志的函数。`console.log` 对应 `print`。

### 5.2 API：把一个 action 变成一次异步往返

```ts
// TS
const apiMiddleware =
  (service: ShopListService): Middleware<AppState, AppAction> =>
  ({ dispatch }) => next => action => {
    next(action);                                  // 先让 reducer 设置 isLoading = true
    if (action.type !== 'loadItems') return;
    (async () => {                                 // 发起后不等待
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
                next(action)                       // 先让 reducer 设置 isLoading = true
                guard case .loadItems = action else { return }
                Task { @MainActor in               // 发起后不等待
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

| TS | Swift | 说明 |
|---|---|---|
| 立即执行的 `(async () => { … })()` | `Task { … }` | 都是"启动一个异步任务但不等它"，所以 `dispatch` 会立刻返回，UI 不会卡住 |
| `try { await … } catch (e)` | `do { try await … } catch` | Swift 在可能抛错的调用前必须写 `try` |
| 无需额外处理（JS 是单线程事件循环，回调总在主线程） | `@MainActor` | Swift 的 `Task` 可能在后台线程执行；ReduxKit 的 `Store` 标注了 `@MainActor`，所以回来 `dispatch` 时必须回到主 actor，否则**编译不过** |
| `ShopListService` 是一个 `interface` | `ShopListService` 是一个 `protocol` | 测试时都可以注入假实现 |

**关键点相同：**结果不是作为 `dispatch` 的返回值回来，而是作为一个**新 action**（`loadSucceeded` / `loadFailed`）从链条顶端重新进入。

### 5.3 持久化：关注状态的**变化**，而不是 action 本身

```ts
// TS
const persistenceMiddleware =
  (service: ShopListService): Middleware<AppState, AppAction> =>
  ({ getState }) => next => action => {
    const before = getState().list.items;
    next(action);
    const after = getState().list.items;
    if (action.type === 'loadSucceeded') return;   // 不要把刚读到的再写回去
    if (after === before) return;                  // 引用相等：数组没被替换就是没变
    service.save(after).catch(() => {});           // 发起后不等待，忽略错误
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
                if case .loadSucceeded = action { return }   // 不要把刚读到的再写回去
                guard after != before else { return }        // 值相等：逐个比较元素
                Task { try? await service.save(after) }      // 发起后不等待，忽略错误
            }
        }
    }
}
```

这一段最能体现两种语言的差异：

- **TS 用 `===`（引用相等）。**它之所以成立，是因为 Redux 的约定是"状态不可变，变了就换一个新数组"。如果有人违反约定、原地 `push`，`===` 依然为 `true`，保存就被跳过了。这个约定只能靠纪律或 Immer 之类的库来保证。
- **Swift 用 `!=`（值相等）。**`[ShopItem]` 是值类型，`ShopItem` 实现了 `Equatable`，所以比较的是**内容**。`before` 是一份独立的拷贝（写时复制，copy-on-write），不可能被别人原地改掉。不可变性由**语言**保证，不靠约定。
- `try?` 对应 `.catch(() => {})`：都是"失败了就算了"。

---

## 6. 把链条拼起来：`applyMiddleware` vs `Store.init`

这是两边**最像**的一段代码，连技巧都一样。

```ts
// TS：一个最小的 createStore + applyMiddleware
function createStore<S, A>(
  reducer: (s: S, a: A) => S,
  initialState: S,
  middlewares: Middleware<S, A>[] = [],
) {
  let state = initialState;
  const listeners = new Set<(s: S) => void>();

  // 最内层：真正运行 reducer
  const reduce: Dispatch<A> = action => {
    state = reducer(state, action);
    listeners.forEach(l => l(state));
  };

  let dispatch: Dispatch<A> = () => { throw new Error('still building'); };

  const api: MiddlewareAPI<S, A> = {
    getState: () => state,
    dispatch: action => dispatch(action),   // ← 延迟引用：调用时才去找最终的 dispatch
  };

  // 从右往左包裹：middlewares[0] 在最外层
  dispatch = middlewares.reduceRight((next, mw) => mw(api)(next), reduce);

  return { getState: api.getState, dispatch: (a: A) => dispatch(a) };
}
```

```swift
// Swift：ReduxKit Store.init
let reduce: Dispatch<Action> = { [unowned self] action in
    self.reduce(action)
}

self.dispatchFunction = middleware.reversed().reduce(reduce) { next, middleware in
    middleware(
        { [unowned self] in self.state },                    // getState
        { [unowned self] action in self.dispatch(action) }   // ← 同样是延迟引用
    )(next)
}
```

| 步骤 | TS | Swift |
|---|---|---|
| 最内层 | `reduce` 闭包 | `reduce` 闭包 |
| 从右往左折叠 | `arr.reduceRight(f, init)` | `arr.reversed().reduce(init, f)` |
| 每一步 | `mw(api)(next)` | `middleware(getState, dispatch)(next)` |
| 给 middleware 的 `dispatch` | `action => dispatch(action)`，调用时才读取变量 | `{ action in self.dispatch(action) }`，调用时才走 `self` |
| 捕获外部对象 | 直接捕获，GC 负责回收 | 写 `[unowned self]`：避免 store → 闭包 → store 的循环引用（ARC 不会自动打破循环） |

**为什么 `dispatch` 必须是"延迟引用"？**拼装链条时，最终的 `dispatch` 还不存在（它正是拼装的结果）。所以交给 middleware 的不能是"当前的 dispatch"，而必须是"到时候去找真正的 dispatch"的一个小函数。这样 `apiMiddleware` 在请求完成后 `dispatch(.loadSucceeded)` 时，action 会从**链条顶端**重新进入，再次经过 logging → api → persistence → reducer。两种语言用的是同一个技巧。

### 洋葱模型

`[logging, api, persistence]` 拼好以后，一次 dispatch 的执行顺序是这样的：

```mermaid
sequenceDiagram
    participant D as dispatch
    participant L as logging
    participant A as api
    participant P as persistence
    participant R as reducer
    D->>L: action
    Note over L: 前置：log("→ action")
    L->>A: next(action)
    A->>P: next(action)
    Note over P: 前置：记录 before
    P->>R: next(action)
    R-->>P: 状态已更新
    Note over P: 后置：比较并保存
    P-->>A: 返回
    Note over A: 后置：若是 loadItems<br/>启动 Task
    A-->>L: 返回
    Note over L: 后置：log 新状态
```

这和 Koa 的洋葱模型完全一致：

```ts
// Koa：前置 → await next() → 后置
app.use(async (ctx, next) => {
  console.log('→', ctx.path);
  await next();
  console.log('=', ctx.status);
});
```

区别只在于 Redux / ReduxKit 的 `next` 是**同步**的（reducer 是纯函数，瞬间完成），所以不需要 `await next()`。异步工作在 `next` 返回之后另起一个任务（`async () => {}` / `Task {}`）来做。

---

## 7. 真正的差异汇总

| 维度 | TS（Redux） | Swift（ReduxKit） |
|---|---|---|
| 签名形状 | `api => next => action` | `(getState, dispatch) -> next -> action`，同构 |
| action 类型 | 判别联合 + `type` 字符串 | `enum` + 关联值，编译器强制穷尽 |
| 状态不可变 | 约定（或借助 Immer），`===` 判断变化 | 值类型由语言保证，`==` 判断变化 |
| 异步 | Promise / `async`，单线程事件循环 | `Task` + `async/await`；必须用 `@MainActor` 回到主线程 |
| 闭包生命周期 | 随便存，GC 回收 | 存下来要标 `@escaping`；捕获 `self` 要考虑 `[weak self]` / `[unowned self]`（ARC） |
| `dispatch` 返回值 | 可以返回值（redux-thunk 返回 Promise，测试可 `await store.dispatch(…)`） | `Void`；测试通过等待后续 action 或状态变化来断言 |
| thunk（action 是函数） | redux-thunk：`dispatch(async (dispatch) => …)` | 需要在 enum 里加 `case run((Dispatch) async -> Void)`，并且这个 case 无法自动 `Equatable`，所以 ReduxKit 没有采用，改为由 middleware 响应普通 action |
| 生态 | redux-logger、redux-thunk、redux-saga、RTK Query… | 自己写（约十几行一个），或用 ReSwift、TCA |

---

## 8. 常见错误：两种语言里一模一样

| 错误 | TS 写法 | Swift 写法 | 后果 |
|---|---|---|---|
| 忘记调用 `next` | 没写 `next(action)` | 没写 `next(action)` | action 被悄悄吞掉，UI 不更新 |
| 调用两次 `next` | `next(action); next(action);` | 同左 | reducer 执行两次，商品重复添加 |
| 对**同一个** action 用 `dispatch` 而不是 `next` | `dispatch(action)` | `dispatch(action)` | 从顶端重新进入，无限循环 |
| 在 middleware 里直接改状态 | `getState().list.items.push(x)` | 无法编译：`getState()` 返回的是值的拷贝 | TS 里会破坏不可变性；Swift 里根本做不到 |

最后一行再次说明：**同一套设计，Swift 把很多 TS 里"靠约定"的规则变成了"靠编译器"。**

---

## 结论

- Swift 的 `Middleware` 就是 Redux 的 `store => next => action`。三层嵌套闭包等于三层柯里化，分别在建 store 时、拼链条时、每次 dispatch 时被调用。
- 链条的拼装（`reduceRight` ↔ `reversed().reduce`）以及给 middleware 一个"延迟引用的 dispatch"，两边是同一个技巧。执行顺序是 Koa 式的洋葱模型。
- ShopList 的三个 middleware 都能逐行翻译成 TS：日志在 `next` 前后打印，API 在 `next` 之后发起不等待的异步任务、用新 action 回传结果，持久化比较 `next` 前后的状态。
- 真正的差异在语言层面：`enum` 取代字符串 `type`；值类型和 `==` 取代"不可变约定"和 `===`；`@MainActor` 取代"JS 天然单线程"；`@escaping` 和 `[unowned self]` 是 ARC 下必须面对的内存问题。

---
← [5.5 · Middleware：副作用与异步（英文）](../../05-deep-dives/05-middleware.md) · 下一篇 → [5.6 · 接入 UIKit（英文）](../../05-deep-dives/06-connecting-uikit.md) · [概念地图](../03-concept-map.md)
