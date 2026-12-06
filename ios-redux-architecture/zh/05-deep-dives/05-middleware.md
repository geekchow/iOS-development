# 05.5 · Middleware：副作用与异步

> 英文原文：[5.5 — Middleware: Side Effects and Async](../../05-deep-dives/05-middleware.md)
>
> **你在哪里：**8 篇深入专题中的第 5 篇。**对应示例步骤：**1、3、4、5、9。
> **读完本篇你会知道：**middleware 的函数签名，如何读懂三层嵌套闭包，以及 ShopList 的三个 middleware（日志、API（Application Programming Interface，应用程序编程接口）、持久化），包括它们各自相对于 reducer 在什么时机运行。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| API | Application Programming Interface | 应用程序编程接口 |
| UI | User Interface | 用户界面 |

## 为什么需要它
reducer 必须是纯函数，可真实的应用要请求服务器、保存文件、上报埋点（问题 P4）。middleware 就是专门安放这类工作的地方。它位于 **`dispatch` 和 reducer 之间**，能看到每一个 action，并且可以在状态变化之前和之后各做一些事。

## 函数签名

```swift
public typealias Middleware<State, Action> =
    (_ getState: @escaping () -> State,
     _ dispatch: @escaping Dispatch<Action>)
    -> (_ next: @escaping Dispatch<Action>)
    -> Dispatch<Action>
```

三层嵌套函数看着吓人。把它们读成**三个时间点**就好理解了：

| 层 | 何时调用 | 拿到什么 | 用来做什么 |
|---|---|---|---|
| 外层 `{ getState, dispatch in` | 构建 store 时调用一次 | 读取状态的能力；发起新 action 的能力 | 捕获依赖 |
| 中层 `{ next in` | 构建链时调用一次 | 链上剩下的部分 | — |
| 内层 `{ action in` | **每次 dispatch 都调用** | 当前 action | 真正干活的地方 |

内层闭包决定这个 action 的去向：

| 内层闭包的写法 | 效果 |
|---|---|
| `next(action)` | 原样传下去（最常见的情况） |
| 先做事，再 `next(action)` | 在 reducer **之前**基于状态做事 |
| 先 `next(action)`，再做事 | 在 reducer **之后**基于状态做事 |
| 什么都不做（不调用 `next`） | **吞掉**这个 action，reducer 永远看不到它 |
| `next(otherAction)` | 把它变换成另一个 action |
| `dispatch(newAction)` | 从链顶发起一个新的 action |

## ShopList 的三个 middleware

### 1. 日志：前后各记一笔

```swift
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

它排在列表第一位，所以是最外层：在其他任何人看到 action 之前先把它记下来，又在所有人都处理完之后记录最终状态。`log` 参数是注入进来的，这样测试就能截获输出的每一行。

### 2. API：把一个 action 变成一次异步往返

```swift
public func apiMiddleware(service: ShopListService) -> Middleware<AppState, AppAction> {
    return { _, dispatch in
        return { next in
            return { action in
                next(action)                       // let the reducer set isLoading = true
                guard case .loadItems = action else { return }
                Task { @MainActor in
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

*`.loadItems` 是怎样变成一次网络往返的？*

```mermaid
sequenceDiagram
  participant V as 视图
  participant MW as apiMiddleware
  participant R as Reducer
  participant Svc as ShopListService
  V->>MW: .loadItems
  MW->>R: next(.loadItems)
  R-->>V: isLoading = true
  MW->>Svc: Task { await fetchItems() }
  Note right of MW: dispatch() 此刻就返回，<br/>界面保持响应
  Svc-->>MW: items（或错误）
  MW->>MW: dispatch(.loadSucceeded(items))
  Note over MW,R: 从链顶重新进入：<br/>logging → api → persistence → reducer
  R-->>V: items，isLoading = false
```

要点：
- `next(action)` 写在**最前面**，所以加载指示器会在请求发出之前就出现。
- `Task` 没有被 await。`dispatch` 立即返回，结果稍后以一个**新的 action** 的形式到达。
- `Task { @MainActor in … }` 保证后续的 `dispatch` 发生在 main actor 上，这是 store 的要求。
- service 是一个**协议**（`ShopListService`），所以测试可以注入桩实现（[5.8，英文](../../05-deep-dives/08-testing.md)）。

### 3. 持久化：响应「变化」，而不是响应 action

```swift
public func persistenceMiddleware(service: ShopListService) -> Middleware<AppState, AppAction> {
    return { getState, _ in
        return { next in
            return { action in
                let before = getState().list.items
                next(action)
                let after = getState().list.items
                if case .loadSucceeded = action { return }   // don't write back what we just read
                guard after != before else { return }
                Task { try? await service.save(after) }
            }
        }
    }
}
```

这个 middleware 不关心运行的是*哪个* action。它比较 `next` 前后的商品列表，有差异就保存。下个月新增一个 action，比如 `.renameItem`，保存功能照样生效，这段代码一行都不用改。

## 顺序很重要

*为什么顺序是 `[logging, api, persistence]`？*

```mermaid
flowchart LR
  L["logging<br/>（最外层）"] --> A["api"] --> P["persistence"] --> R["reducer"]
```

- **日志放第一位**，这样它能记录每一个 action，包括可能被后面某个 middleware 吞掉的那些，同时也能看到最终状态。
- **api 放在 persistence 前面**在这里是随意的，因为两者都不会吞掉 action。如果你加一个「登录守卫」middleware，在未登录时吞掉 action，那它就应该放在 api *之前*，这样被拦下的请求根本不会发出。

有一个测试专门检查这个顺序：`A before → B before → reducer → B after → A after`（见 `testMiddlewareRunsInOrderAroundTheReducer`）。

## middleware 擅长的其他工作
| Middleware | 做什么 |
|---|---|
| 埋点统计 | 先 `next(action)`，再对选定的 case 调用 `analytics.track(action)` |
| 防抖 / 节流 | 延迟 `.search(query)`，并取消上一个 `Task` |
| 登录守卫 | 没有会话时吞掉需要会话的 action，并派发 `.showLogin` |
| 崩溃面包屑 | 保留最近 50 个 action，附加到崩溃报告里 |
| Thunk | 接受携带自身异步代码的 `.run { dispatch in … }` action（redux-thunk 风格） |

## ⚓ 回到示例
- **步骤 1。**`logging → api → persistence → reduce` 这条链在 `Store.init` 中组装完成。
- **步骤 3。**`.loadItems`：logging 打印 `→ loadItems`；api 先调用 `next`，再启动 `Task`；persistence 发现商品没有变化。
- **步骤 4。**`.loadSucceeded`：由 api 派发；依次穿过三个 middleware；由于 `if case .loadSucceeded` 这道守卫，persistence 跳过保存。
- **步骤 5。**`.addItem`：商品变了，于是 persistence 调用 `service.save`。
- **步骤 9。**控制台日志就是 logging middleware 的输出，每个 action 一条。

## 出错时的表现
| 错误 | 结果 |
|---|---|
| 忘了调用 `next(action)` | action 悄无声息地消失，UI（User Interface，用户界面）永远不更新 |
| 调用了两次 `next` | reducer 执行两次：商品被重复添加 |
| 对*同一个* action 用 `dispatch(action)` 代替 `next(action)` | 无限循环：这个 action 永远在从链顶重新进入 |
| 在后台线程 `dispatch`（没有切回 `@MainActor`） | ReduxKit 的 store 标记了 `@MainActor`，会直接编译报错 |
| 在 middleware 里修改共享状态 | 重新引入 P2；middleware 只应调用服务和派发 action |

---
← [05.4 · Store：从零开始构建](04-store.md) · 下一篇 → [5.6 · 连接 UIKit（英文）](../../05-deep-dives/06-connecting-uikit.md) · [概念地图](../03-concept-map.md)
