# 06 · 完整演练：一次点击，逐层穿过整个 Redux 应用

> 英文原文：[Part 6 — Full Walkthrough: One Tap, Every Layer](../06-walkthrough.md)
>
> **你在哪里：**第六阶段，把所有部件放在一起，以完整深度走一遍。
> **读完本篇你会知道：**当 Alex 在「清单」标签页上点击 **Milk**（步骤 6）时，到底运行了什么、按什么顺序、在哪个线程上；以及异步加载（步骤 3–4）和它有什么不同。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| VC | View Controller | 视图控制器 |
| ID | Identifier | 标识符 |
| UI | User Interface | 用户界面 |

## 起点
加载已经完成（步骤 4），Alex 也已经添加了 Apples（步骤 5）：

```swift
AppState(
  list: ListState(items: [Milk, Eggs ✓, Coffee beans, Apples], isLoading: false, errorMessage: nil),
  filter: .all
)
```

订阅者：清单页 VC（View Controller，视图控制器）的 `render` 闭包。观察者：通过 `objectWillChange` 观察 store 的 `SummaryView`。

## 这次点击，逐行拆解

*从手指按下到两个页面都更新，中间发生了什么？*

```mermaid
sequenceDiagram
  autonumber
  participant U as UIKit（主运行循环）
  participant VC as ShopListViewController
  participant S as Store
  participant L as logging
  participant A as api
  participant P as persistence
  participant R as appReducer
  participant SW as SummaryView
  U->>VC: didSelectRowAt [0]
  VC->>S: dispatch(.toggleItem(id: milk))
  S->>L: dispatchFunction(action)
  L->>L: 记录 "→ toggleItem(...)"
  L->>A: next(action)
  A->>P: next(action)<br/>（不是 .loadItems，不起 Task）
  P->>P: before = items
  P->>S: next(action) = reduce
  S->>S: objectWillChange.send()
  S->>R: reducer(state, action)
  R-->>S: 新状态（Milk ✓）
  S->>VC: render(state)
  VC->>VC: visibleItems 变了<br/>→ reloadData()
  S-->>P: 返回
  P->>P: after != before<br/>→ Task { save }
  P-->>A: 返回
  A-->>L: 返回
  L->>L: 记录 "= 4 items, 2 to buy"
  L-->>VC: dispatch 返回
  Note over SW: 下一帧：<br/>SwiftUI 重新计算 body<br/>「2 of 4 left to buy」
```

| # | 位置 | 发生了什么 | 代码 |
|---|---|---|---|
| 1 | UIKit | 运行循环投递触摸事件，表格调用代理方法 | `tableView(_:didSelectRowAt:)` |
| 2 | VC | 把手势变成数据，用的是商品的 **ID** | `store.dispatch(.toggleItem(id: items[indexPath.row].id))` |
| 3 | Store | 调用预先拼好的链 | `dispatchFunction(action)` |
| 4–5 | logging | 先记日志，再往下传 | `log("→ …"); next(action)` |
| 6 | api | 不是 `.loadItems`，所以只是往下传 | `next(action); guard case .loadItems …` |
| 7–8 | persistence | 给商品列表拍个快照，再往下传 | `let before = …; next(action)` |
| 9 | Store | 通知 SwiftUI「马上要变了」 | `objectWillChange.send()` |
| 10–11 | Reducer | `listReducer` 按 ID 找到 Milk，翻转 `isBought`；`filterReducer` 原样返回 `.all` | `state.items[index].isBought.toggle()` |
| 12–13 | Store → VC | **唯一**一次状态写入，然后遍历订阅者；VC 发现 `visibleItems` 变了，重新加载表格 | `state = reducer(…)`；`render(state)` |
| 14–15 | persistence | 商品有变化，于是启动一个保存用的 `Task`（稍后执行） | `Task { try? await service.save(after) }` |
| 16–19 | logging | 读取最终状态并记日志 | `log("  = 4 items, 2 to buy, filter: All")` |
| — | SwiftUI | 在下一次渲染时重新计算 `SummaryView.body`：进度 50%，Milk 出现在「Bought」分组下 | `store.state.progress` |

**第 2 到第 19 步全部在主线程上同步执行。**`dispatch` 返回到 VC 的那一刻，表格已经重新加载完毕，状态也已是最终值。只有保存（那个 `Task`）和 SwiftUI 的重新渲染发生在之后。

## 对照：异步加载（步骤 3–4）

*异步 action 有什么不一样？*

```mermaid
sequenceDiagram
  participant SD as SceneDelegate
  participant S as Store + 链
  participant R as Reducer
  participant T as Task（异步）
  participant Svc as FakeShopListService
  SD->>S: dispatch(.loadItems)
  S->>R: （经 logging → api<br/>→ persistence）
  R-->>S: isLoading = true
  S-->>SD: 渲染加载圈，dispatch 返回
  S->>T: api 启动<br/>Task { @MainActor }
  T->>Svc: await fetchItems()
  Note over T,Svc: 0.8 秒，主线程空闲
  Svc-->>T: [Milk, Eggs ✓, Coffee beans]
  T->>S: dispatch(.loadSucceeded(items))
  S->>R: （再走一遍整条链）
  R-->>S: items，isLoading = false
  S-->>SD: 渲染表格
```

和点击相比的不同之处：
1. 一次用户意图产生了**两次** dispatch，两者在时间上是分开的。
2. 第二次 dispatch 来自 **middleware**，而不是视图，但它走的是完全相同的链和 reducer。日志、持久化（它会跳过 `.loadSucceeded`）和两个页面都把它当成普通 action 对待。
3. 在两次 dispatch 之间，应用完全可以交互，这就打开了一个真实的竞态（[第 1 篇](01-why.md)里的问题 P5）。假设 Alex 在全新启动后的这 0.8 秒里添加了 Apples：
   - `.addItem` 被正常处理：状态里现在是 `[Apples]`。
   - `persistenceMiddleware` 发现商品变了，于是**把 `[Apples]` 保存下来，覆盖了服务器上原有的三个商品**。
   - `.loadSucceeded([Milk, Eggs, Coffee beans])` 到达（这是服务器在收到请求时准备好的响应），并**替换**了 `items`，于是 Apples 从屏幕上消失了。

   结果是屏幕上显示旧的三个商品，而服务器上只剩 Apples。Redux 并不能阻止这种情况，但它让问题变得*可见*：日志里清清楚楚地按顺序列出 `loadItems`、`addItem`、`loadSucceeded`，而[交互演示](../demo/redux-flow.html)可以让你一步步复现它。修复办法有三种：在 reducer 里合并而不是替换；在 action 里携带请求 ID，忽略过期的响应；或者在首次加载完成前不做持久化（在状态里加一个 `hasLoaded` 标志，由 `persistenceMiddleware` 检查）。

## 日志讲述了全部经过

```
→ loadItems
  = 0 items, 0 to buy, filter: All
→ loadSucceeded([...])
  = 3 items, 2 to buy, filter: All
→ addItem(id: 9F3C…, name: "Apples")
  = 4 items, 3 to buy, filter: All
→ toggleItem(id: EF36…)
  = 4 items, 2 to buy, filter: All
→ setFilter(ShopListCore.Filter.toBuy)
  = 4 items, 2 to buy, filter: To buy
→ clearBought
  = 2 items, 2 to buy, filter: To buy
```

从 `AppState()` 出发，把这些 action 依次喂给 `appReducer`，得到的最终状态分毫不差。这就是最简单形式的**时间旅行调试**：记录 action，重放它们，然后在其中前后单步。

## 同一次演练，交互版
[`demo/redux-flow.html`](../demo/redux-flow.html) 把上面两段序列做成了动画：选一个 action，就能看到它依次点亮每个 middleware、reducer、状态差异，以及两个页面。在浏览器里打开即可（如果在 GitHub 上看，GitHub 只显示 HTML 源码，需要先下载）。

---
← [05.8 · 测试](05-deep-dives/08-testing.md) · 下一篇 → [07 · 陷阱与下一步（英文）](../07-next-steps.md)
