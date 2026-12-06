# 05.4 · Store：从零开始构建

> 英文原文：[5.4 — The Store: Building It from Scratch](../../05-deep-dives/04-store.md)
>
> **你在哪里：**8 篇深入专题中的第 4 篇，也是整个库的核心。**对应示例步骤：**1、2、6。
> **读完本篇你会知道：**ReduxKit 中 `Store` 的每一行代码：`dispatch` 如何工作，middleware 链如何组装，订阅如何添加和移除，以及 store 为什么既是 `@MainActor` 又是 `ObservableObject`。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| VC | View Controller | 视图控制器 |
| UI | User Interface | 用户界面 |
| UUID | Universally Unique Identifier | 通用唯一标识符 |

## 为什么需要它
State、action 和 reducer 只是一些类型和函数。总得有个东西来**持有**当前状态，在 action 到来时**运行** reducer，并**通知**各个视图。这个东西就是 store，而且整个应用里只有一个。

## 它对外暴露什么

```swift
@MainActor
public final class Store<State, Action>: ObservableObject {
    public private(set) var state: State                       // read-only from outside
    public init(initialState: State,
                reducer: @escaping Reducer<State, Action>,
                middleware: [Middleware<State, Action>] = [])
    public func dispatch(_ action: Action)                      // the only way in
    public func subscribe(_ onChange: @escaping (State) -> Void) -> Subscription
}
```

只有四个成员，其余全部是 private。

## 完整实现（带注释）

```swift
@MainActor
public final class Store<State, Action>: ObservableObject {

    public private(set) var state: State

    private let reducer: Reducer<State, Action>
    private var dispatchFunction: Dispatch<Action>!
    private var subscribers: [UUID: (State) -> Void] = [:]
    private var isReducing = false

    public init(
        initialState: State,
        reducer: @escaping Reducer<State, Action>,
        middleware: [Middleware<State, Action>] = []
    ) {
        self.state = initialState
        self.reducer = reducer

        // ① The innermost step of the chain: run the reducer.
        let reduce: Dispatch<Action> = { [unowned self] action in
            self.reduce(action)
        }

        // ② Wrap it with each middleware, so that middleware[0] runs first:
        //    dispatch -> m0 -> m1 -> ... -> reduce
        self.dispatchFunction = middleware.reversed().reduce(reduce) { next, middleware in
            middleware(
                { [unowned self] in self.state },                  // getState
                { [unowned self] action in self.dispatch(action) } // dispatch (from the top)
            )(next)
        }
    }

    public func dispatch(_ action: Action) {
        dispatchFunction(action)                                   // ③
    }

    public func subscribe(_ onChange: @escaping (State) -> Void) -> Subscription {
        let id = UUID()
        subscribers[id] = onChange
        onChange(state)                                            // ④ render immediately
        return Subscription { [weak self] in
            self?.subscribers[id] = nil                            // ⑤ unsubscribe
        }
    }

    private func reduce(_ action: Action) {
        precondition(!isReducing, "Reducers must not dispatch actions.") // ⑥
        isReducing = true
        objectWillChange.send()                                    // ⑦ SwiftUI
        state = reducer(state, action)                             // ⑧ the only write
        isReducing = false
        for onChange in subscribers.values {                       // ⑨ UIKit & others
            onChange(state)
        }
    }
}
```

### ①–② 链只构建一次
middleware 链在 `init` 中**只构建一次**，做法是把函数一层层包起来。以 `[logging, api, persistence]` 为例：

```
reduce                                         (start)
persistence(next: reduce)                      (wrap 1, last middleware first)
api(next: persistence(next: reduce))           (wrap 2)
logging(next: api(next: persistence(...)))     (wrap 3) → stored as dispatchFunction
```

正是 `reversed()` 让 `middleware[0]` 成为**最外层**：它最先看到每个 action，也最后看到最终状态。

*组装好之后的 `dispatchFunction` 长什么样？*

```mermaid
flowchart LR
  D["dispatch(action)"] --> L["logging"]
  L -- next --> A["api"]
  A -- next --> P["persistence"]
  P -- next --> R["reduce()"]
  R --> S[("state")]
  R --> N["通知订阅者"]
  A -. "store.dispatch(newAction)<br/>（从链顶重新进入）" .-> D
```

每个 middleware 都会拿到两个不同的「dispatch」函数，二者的区别很关键：
- **`next`** 把 action 交给链上*剩下的*部分。
- **`dispatch`** 从*链顶*发起一个*新的* action，重新经过每一个 middleware。`apiMiddleware` 正是这样送出 `.loadSucceeded` 的。

### ③ dispatch 只是一次函数调用
没有队列，也不切换线程。整条链、reducer 和通知都在 `dispatch` 返回之前同步执行完毕。当 VC（View Controller，视图控制器）里的 `store.dispatch(.toggleItem(id:))` 返回时，`store.state` 已经更新好了。

### ④ 订阅时立即调用一次
`subscribe` 会立刻用当前状态调用一次闭包。视图因此不必写两套渲染逻辑（「初始设置」和「变化时」），只需要一个 `render(state)`。

### ⑤ 订阅
`subscribe` 返回一个 `Subscription` 令牌。订阅者把它存在一个属性里；VC 被释放时，令牌随之释放，它的 `deinit` 会把闭包移除：

```swift
@MainActor
public final class Subscription {
    private var onCancel: (@MainActor () -> Void)?
    init(onCancel: @escaping @MainActor () -> Void) { self.onCancel = onCancel }

    public func cancel() { onCancel?(); onCancel = nil }

    deinit {
        // deinit is not main-actor isolated, so hop back to the main actor.
        if let onCancel { Task { @MainActor in onCancel() } }
    }
}
```

这和 Combine 的 `AnyCancellable` 是同一种模式。两处 `weak` 引用保证不会泄漏：令牌弱引用 store（⑤ 中的 `[weak self]`），订阅闭包则应当弱引用 VC（`[weak self] state in self?.render(state)`，见 [5.6，英文](../../05-deep-dives/06-connecting-uikit.md)）。

### ⑥ reduce 期间不许 dispatch
如果 reducer 能派发 action，状态就会在一次变更的半途中再次改变。`precondition` 让这种情况直接崩溃，而不是留下一个谜。（订阅者是在 `isReducing` 复位*之后*才被调用的，所以这道检查拦不住它们。在订阅者里派发会引发嵌套更新，见下面的出错表。）从 **middleware** 里派发则完全没问题，而且是预期用法：等到异步 `Task` 真正执行时，当前这次 reduce 早已结束。

### ⑦–⑨ 一次写入，两条通知路径
⑧ 这一行是整个应用里**唯一**给状态赋值的地方。围绕它：
- `objectWillChange.send()` 通知 SwiftUI 重新计算所有观察这个 store 的 `body`（[5.7，英文](../../05-deep-dives/07-connecting-swiftui.md)）。
- 订阅者循环调用每一个 UIKit 的 `render`（[5.6，英文](../../05-deep-dives/06-connecting-uikit.md)）。

## 为什么是 @MainActor？
状态由 UI（User Interface，用户界面）代码读取，而 UIKit 和 SwiftUI 都必须在主线程上更新。把 store 标记为 `@MainActor` 意味着：
- `dispatch` 只能在 main actor 上调用；从后台线程调用会被编译器拒绝。
- reducer 和订阅者总是在主线程上运行，所以 `render` 可以直接操作视图。
- 异步 middleware 用 `Task { @MainActor in dispatch(...) }` 切回主线程。

代价是：reducer 必须足够快。任何耗时的工作都应该放到 middleware 里，离开 main actor 去做。

## 为什么是 ObservableObject？
它只多花一行代码（`objectWillChange.send()`），就能让同一个 store 在 SwiftUI 里配合 `@EnvironmentObject`/`@ObservedObject` 使用。在 iOS 17 及以上版本，也可以改用 `@Observable` 宏（[5.7，英文](../../05-deep-dives/07-connecting-swiftui.md)）。

## 组合根
应用在一个函数里组装它的 store，测试也共用这个函数：

```swift
@MainActor
public func makeShopListStore(service: ShopListService, initialState: AppState = AppState(),
                              log: @escaping (String) -> Void = { print($0) })
    -> Store<AppState, AppAction> {
    Store(initialState: initialState, reducer: appReducer, middleware: [
        loggingMiddleware(log: log),
        apiMiddleware(service: service),
        persistenceMiddleware(service: service),
    ])
}

// SceneDelegate
private let store = makeShopListStore(service: FakeShopListService())
```

store **只创建一次**，然后**传进去**（UIKit 用构造器注入，SwiftUI 用 environment）。不要把它做成全局单例；用注入的方式，预览和测试才能各自使用自己的 store。

## ⚓ 回到示例
- **步骤 1。**`makeShopListStore` 构建出 `logging → api → persistence → reduce`。
- **步骤 2。**VC 调用 `subscribe`，立即用空状态执行一次 `render`；订阅者数量为 1。
- **步骤 6。**`dispatch(.toggleItem)` → 经过整条链 → ⑧ 写入新状态 → ⑦ SwiftUI 的 Summary 失效重算 → ⑨ UIKit 的列表重新渲染。这一切都发生在 `dispatch` 返回之前。

## 出错时的表现
| 错误 | 结果 |
|---|---|
| 没有保存 `Subscription`（`_ = store.subscribe…`） | 令牌当场被释放；视图只渲染一次，之后再也不更新 |
| 订阅闭包里强引用 `self` | store → 闭包 → VC 形成循环，VC 永远不会被释放 |
| 两个 store | 又回到两个数据源（P1） |
| 在后台队列调用 `dispatch` | 有 `@MainActor` 时是编译错误（这是好事）；没有它就会出现数据竞争 |
| 在订阅者里同步派发 action | 在通知循环内部发生嵌套更新：其他订阅者会被调用两次且顺序错乱；如果订阅者每次变化都派发，就会无限循环。应当改为从用户事件或 middleware 里派发 |

---
← [05.3 · Reducer：纯函数的状态转换](03-reducers.md) · 下一篇 → [05.5 · Middleware：副作用与异步](05-middleware.md) · [概念地图](../03-concept-map.md)
