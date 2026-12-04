# 04 · 贯穿示例：ShopList 购物清单

> 英文原文：[Part 4 — The Running Example: ShopList](../04-running-example.md)
>
> **你在哪里：**第四阶段，整个系列的主线。
> **读完本篇你会知道：**示例应用长什么样，以及一次使用过程的浅层追踪。后面每一篇深入专题都会回到这里编号的步骤。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| UUID | Universally Unique Identifier | 通用唯一标识符 |

## 三句话介绍这个应用

**ShopList**（代码在 [`sample/`，英文](../sample/README.md)）是一个有两个标签页的购物清单：**List** 是一个 UIKit 表格，可以添加、勾选、左滑删除和筛选商品；**Summary** 是一个 SwiftUI 页面，有进度条、已购商品列表，以及「Clear bought」和「Reload」两个按钮。两个标签页连接的是**同一个** `Store<AppState, AppAction>`，它在 `SceneDelegate` 里只创建一次。一个模拟服务器会在 0.8 秒后返回保存的清单，日志 middleware 会把每个 action 打印到 Xcode 控制台。

## 状态、action 和 middleware 一览

```swift
struct AppState  { var list: ListState; var filter: Filter }
struct ListState { var items: [ShopItem]; var isLoading: Bool; var errorMessage: String? }

enum AppAction {
    case addItem(id: UUID, name: String), toggleItem(id: UUID), deleteItem(id: UUID)
    case clearBought, setFilter(Filter)
    case loadItems, loadSucceeded([ShopItem]), loadFailed(String)
}

middleware: [loggingMiddleware, apiMiddleware, persistenceMiddleware]
```

## 故事

**Alex** 去超市之前打开了 ShopList。

### 第 1 步：创建 store
`SceneDelegate` 调用 `makeShopListStore(service: FakeShopListService())`。store 的初始状态是 `AppState()`，也就是一个空清单，`filter = .all`；然后它搭好 middleware 链：**logging → api → persistence → reducer**。

### 第 2 步：页面订阅
`ShopListViewController.viewDidLoad` 调用 `store.subscribe { render($0) }`；store 立即用当前的（空）状态调用一次 `render`。`SummaryView` 以 `@EnvironmentObject` 的形式拿到 store，并在 `body` 里读取 `store.state`。

### 第 3 步：加载
`SceneDelegate` 派发 `.loadItems`。reducer 把 `isLoading` 设为 `true`；两个页面都重新渲染（List 显示加载动画，Summary 禁用「Reload」）。`apiMiddleware` 启动一个 `Task`，调用 `service.fetchItems()`。

### 第 4 步：结果返回
0.8 秒后，`apiMiddleware` 派发 `.loadSucceeded([Milk, Eggs ✓, Coffee beans])`。它再一次走完整条链。reducer 存下这些商品，并把 `isLoading` 设为 `false`。List 显示 3 行；Summary 显示「还有 2/3 件要买」。

控制台：
```
→ loadItems
  = 0 items, 0 to buy, filter: All
→ loadSucceeded([...Milk..., ...Eggs..., ...Coffee beans...])
  = 3 items, 2 to buy, filter: All
```

### 第 5 步：添加商品
Alex 点击 **+**，输入「Apples」。视图控制器派发 `AppAction.add("Apples")`，这是一个 *action creator*，会生成 `.addItem(id: <new UUID>, name: "Apples")`。reducer 把商品追加进去。`persistenceMiddleware` 发现商品变了，就把它们存下来。

### 第 6 步：勾选商品（在 UIKit 标签页）
在超市里，Alex 点了一下 **Milk**。视图控制器派发 `.toggleItem(id: milk.id)`，reducer 翻转 `isBought`。List 那一行出现对勾，而且**不需要任何额外代码**，Summary 标签页就变成了「还有 2/4 件要买」，因为它读取的是同一份状态。

### 第 7 步：筛选
Alex 在分段控件上点了 **To buy**：`.setFilter(.toBuy)`。只有 `filterReducer` 有反应。List 渲染的是 `state.visibleItems` 这个 selector，所以已购商品从表格里消失了，但仍然留在状态里。

### 第 8 步：清空已购（在 SwiftUI 标签页）
在 Summary 上，Alex 点了 **Clear bought items**：`.clearBought`。reducer 删掉 Milk 和 Eggs。Summary 通过 `ObservableObject` 重新渲染，List 通过它的订阅重新渲染。一个 action，两种不同的 UI 框架，一份状态。

### 第 9 步：读日志
现在控制台里每个 action 对应一行。从上往下读，就能确切知道应用是怎么走到当前状态的，这正是 Redux 出名的调试超能力。

## 每篇深入专题覆盖哪些步骤

| 深入专题 | 步骤 |
|---|---|
| 5.1 State | 1、7 |
| 5.2 Action | 5、6、7 |
| 5.3 Reducer | 3、4、5、6、7、8 |
| 5.4 Store | 1、2、6 |
| 5.5 Middleware | 1、3、4、5、9 |
| 5.6 接入 UIKit | 2、5、6、7 |
| 5.7 接入 SwiftUI | 2、8 |
| 5.8 测试 | 全部（每一步都有对应的测试） |

[交互式演示（英文）](../demo/redux-flow.html)可以重放第 3–8 步，观察每个 action 如何穿过整条链。

---
← [03 · Redux 概念地图](03-concept-map.md) · 下一篇 → [05.1 · State：整个应用只有一个值](05-deep-dives/01-state.md)
