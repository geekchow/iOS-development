# 05.3 · Reducer：纯函数的状态转换

> 英文原文：[5.3 — Reducers: Pure State Transitions](../../05-deep-dives/03-reducers.md)
>
> **你在哪里：**8 篇深入专题中的第 3 篇。**对应示例步骤：**3–8。
> **读完本篇你会知道：**「纯」在实践中意味着什么，如何用 Swift 写一个 reducer，如何按切片拆分它，以及 `combineReducers` 和 `pullback` 如何把各部分重新拼起来。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UUID | Universally Unique Identifier | 通用唯一标识符 |
| TCA | The Composable Architecture | 可组合架构 |

## 为什么需要它
总得有个东西来决定每个 action 如何改变状态。如果这个「东西」是一个纯函数，它就不可能有隐藏的输入或隐藏的副作用，因此容易理解，测试也毫不费力。

## 它是什么

```swift
// ReduxKit/Store.swift
public typealias Reducer<State, Action> = (State, Action) -> State
```

这个名字来自 `Array.reduce`：如果你有一串 action，当前状态就是 `actions.reduce(initialState, reducer)`。这在字面上就是成立的，也正因如此，重放一份 action 日志就能复现一个 bug。

### 「纯」意味着

| reducer 可以 | reducer 不可以 |
|---|---|
| 读取它的两个参数 | 读取全局变量、单例、`UserDefaults`、时钟 |
| 构造并返回新状态 | 调用网络、写文件、上报埋点 |
| 调用其他纯函数 | 生成 `UUID()` 或随机数 |
| | 派发 action（ReduxKit 用 `precondition` 强制保证这一点） |

## 用 Swift 写一个
Swift 的 `var` 副本让这件事写起来很舒服：复制输入，修改副本，再返回它。调用方的值永远不会受影响。

```swift
// ShopListCore/Reducers.swift
public func listReducer(_ state: ListState, _ action: AppAction) -> ListState {
    var state = state                       // local copy (value type)
    switch action {
    case let .addItem(id, name):
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return state }
        state.items.append(ShopItem(id: id, name: trimmed))

    case let .toggleItem(id):
        if let index = state.items.firstIndex(where: { $0.id == id }) {
            state.items[index].isBought.toggle()
        }

    case let .deleteItem(id):
        state.items.removeAll { $0.id == id }

    case .clearBought:
        state.items.removeAll { $0.isBought }

    case .loadItems:
        state.isLoading = true
        state.errorMessage = nil

    case let .loadSucceeded(items):
        state.isLoading = false
        state.items = items

    case let .loadFailed(message):
        state.isLoading = false
        state.errorMessage = message

    case .setFilter:
        break // not this reducer's business
    }
    return state
}
```

校验逻辑（「忽略空白名称」）也放在 reducer 里。它是一条业务规则，所以应该和其他规则待在一起，而不是放在弹窗按钮的处理函数里。

## 按切片拆分
状态的每个切片都恰好由一个 reducer 负责：

```swift
public func filterReducer(_ state: Filter, _ action: AppAction) -> Filter {
    if case let .setFilter(filter) = action { return filter }
    return state
}

public func appReducer(_ state: AppState, _ action: AppAction) -> AppState {
    AppState(
        list: listReducer(state.list, action),
        filter: filterReducer(state.filter, action)
    )
}
```

每个 action 都会交给每一个切片 reducer；各个 reducer 只对自己关心的 action 作出反应，对其余的 action 原样返回自己的切片。

*一个 action 如何流过拆分后的各个 reducer？*

```mermaid
flowchart LR
  A["action"] --> AR["appReducer"]
  S["AppState"] --> AR
  AR -- "state.list" --> LR["listReducer"]
  AR -- "state.filter" --> FR["filterReducer"]
  LR --> N["新的 AppState"]
  FR --> N
```

## 通用版本：combineReducers 与 pullback
只有两个切片时，手写 `appReducer` 最清楚。等到有十个切片，ReduxKit 里的两个小工具函数就能消除这些重复：

```swift
// ReduxKit/CombineReducers.swift
/// Runs several reducers over the same state, in order.
public func combineReducers<State, Action>(
    _ reducers: Reducer<State, Action>...
) -> Reducer<State, Action> {
    return { state, action in
        reducers.reduce(state) { current, reducer in reducer(current, action) }
    }
}

/// Lifts a reducer over one slice into a reducer over the whole state.
public func pullback<State, Slice, Action>(
    _ reducer: @escaping Reducer<Slice, Action>,
    at keyPath: WritableKeyPath<State, Slice>
) -> Reducer<State, Action> {
    return { state, action in
        var state = state
        state[keyPath: keyPath] = reducer(state[keyPath: keyPath], action)
        return state
    }
}

// Same behaviour as the hand-written appReducer (a test checks this):
let generic: Reducer<AppState, AppAction> = combineReducers(
    pullback(listReducer,   at: \AppState.list),
    pullback(filterReducer, at: \AppState.filter)
)
```

`pullback` 和 TCA（The Composable Architecture，可组合架构）用的是同一个思路（在那里叫 `Scope`）：一个功能的 reducer 只认识自己的切片，再被「拉回」到整个应用状态上工作。

## ⚓ 回到示例
| 步骤 | Action | 作出反应的 reducer | 变化 |
|---|---|---|---|
| 3 | `.loadItems` | `listReducer` | `isLoading = true`，`errorMessage = nil` |
| 4 | `.loadSucceeded([...])` | `listReducer` | `items = [...]`，`isLoading = false` |
| 5 | `.addItem(id, "Apples")` | `listReducer` | 追加商品 |
| 6 | `.toggleItem(milk.id)` | `listReducer` | Milk 的 `isBought = true` |
| 7 | `.setFilter(.toBuy)` | `filterReducer` | `filter = .toBuy` |
| 8 | `.clearBought` | `listReducer` | 删除已购商品 |

## 出错时的表现
| 错误 | 结果 |
|---|---|
| 在 reducer 里做副作用（网络、存盘） | 每次重放或测试都会再执行一遍；不用 mock 就没法测试 |
| 在 reducer 里派发 action | ReduxKit 里会触发 `precondition` 崩溃：*"Reducers must not dispatch actions."*；否则会出现重入更新，订阅者会看到做了一半的状态 |
| 两个 reducer 写同一个切片 | 出现依赖执行顺序的 bug；谁最后执行谁说了算 |
| 在 reducer 里做重活（每个 action 都给 1 万个商品排序） | 主线程卡顿：reducer 运行在 main actor 上（[7.4，英文](../../07-next-steps.md)） |

---
← [05.2 · Action：所有可能发生的事](02-actions.md) · 下一篇 → [05.4 · Store：从零开始构建](04-store.md) · [概念地图](../03-concept-map.md)
