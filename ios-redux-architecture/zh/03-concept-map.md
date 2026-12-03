# 03 · Redux 概念地图

> 英文原文：[Part 3 — The Concept Map](../03-concept-map.md)
>
> **你在哪里：**第三阶段，从浅层鸟瞰整个领域。
> **读完本篇你会知道：**按依赖顺序排列的七个构成要素，每个要素*负责什么 / 知道什么 / 不能做什么*，以及一张图看完一个 action 的完整流程。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| ID | Identifier | 标识符 |
| I/O | Input/Output | 输入/输出 |
| UUID | Universally Unique Identifier | 通用唯一标识符 |
| VC | View Controller | 视图控制器 |

## 3.1 领域映射：从问题到概念

| # | 现实问题中的要素 | Redux 概念 | 一句话定义 | ShopList 里的类型 |
|---|---|---|---|---|
| 1 | 「应用此刻知道的一切」 | **State（状态）** | 描述整个应用的一个值 | `AppState`（含 `ListState`、`Filter`） |
| 2 | 「发生了一件事」 | **Action** | 描述一个事件或意图的普通值 | `AppAction` 枚举 |
| 3 | 「数据因此怎么变」 | **Reducer** | 纯函数 `(State, Action) -> State` | `appReducer`、`listReducer`、`filterReducer` |
| 4 | 「数据放在哪里，谁能改」 | **Store** | 持有状态，执行 `dispatch`，通知订阅者 | `Store<AppState, AppAction>` |
| 5 | 「和外部世界打交道」 | **Middleware** | 包住 `dispatch`、为它加上副作用的函数 | `loggingMiddleware`、`apiMiddleware`、`persistenceMiddleware` |
| 6 | 「显示数据的页面」 | **Subscriber（订阅者）** | 每次有新状态就会被调用的闭包 | `ShopListViewController.render(_:)`、`SummaryView` |
| 7 | 「从数据算出来的值」 | **Selector** | 从状态派生数据的函数或计算属性 | `visibleItems`、`remainingCount`、`progress` |

每个概念只依赖排在它上面的概念：没有状态，action 就没有意义；reducer 需要前两者；store 需要 reducer；依此类推。

## 3.2 关键角色：负责 / 知道 / 不能

| 角色 | 负责什么 | 知道什么 | **不能**做什么 |
|---|---|---|---|
| **State** | 应用的所有数据 | 什么都不知道（只是普通值） | 持有视图、服务或闭包的引用 |
| **Action** | 一个事件的细节（ID、名称、结果） | 什么都不知道 | 包含逻辑 |
| **Reducer** | 每一种状态转换的规则 | State、Action | 做 I/O（Input/Output，输入/输出）、读时钟、生成 UUID，或派发 action |
| **Store** | 状态唯一的可变副本；订阅者列表 | Reducer、middleware 链 | 包含业务规则 |
| **Middleware** | 副作用 | `getState`、`dispatch`、`next` | 直接修改状态 |
| **视图（订阅者）** | 自己的 UI 控件 | Store（用来读取和派发） | 保留应用数据的副本，或修改状态 |
| **Selector** | 什么都不负责 | State | 有副作用，或把结果存进状态 |

## 3.3 完整流程

*视图派发一个 action 之后，依次发生了什么？*

```mermaid
sequenceDiagram
  participant V as 视图<br/>（UIKit / SwiftUI）
  participant S as Store
  participant L as loggingMiddleware
  participant A as apiMiddleware
  participant R as appReducer
  participant Svc as ShopListService

  V->>S: dispatch(.loadItems)
  S->>L: action
  L->>A: next(.loadItems)
  A->>R: next(.loadItems)
  R-->>S: 新状态<br/>（isLoading = true）
  S-->>V: 通知订阅者 →<br/>渲染加载动画
  A->>Svc: Task { fetchItems() }
  Note over A,Svc: 等待一段时间（await）
  Svc-->>A: [Milk, Eggs, Coffee beans]
  A->>S: dispatch(<br/>.loadSucceeded(items))
  S->>L: action<br/>（再走一遍整条链）
  L->>A: next
  A->>R: next
  R-->>S: 新状态（items，<br/>isLoading = false）
  S-->>V: 通知 → 渲染表格
```

有两点值得注意：

1. **异步结果从最顶端重新进入。** `apiMiddleware` 自己不改状态；它派发一个新的 action，这个 action 和其他 action 一样要经过日志和 reducer。
2. **视图只会看到完整的状态。** 它先按 `isLoading = true` 渲染，之后再渲染完整列表，绝不会看到介于两者之间的状态。

## 3.4 示例代码里什么放在哪儿

*文件在 Swift 包和应用之间是怎么划分的？*

```mermaid
flowchart TB
  subgraph Pkg["ReduxKit 包（macOS + iOS，可测试）"]
    direction TB
    RK["ReduxKit<br/>Store、Reducer、<br/>Middleware、Subscription、<br/>combineReducers、<br/>select、binding"]
    Core["ShopListCore<br/>AppState、AppAction、<br/>reducer、middleware、<br/>selector、服务"]
    T["测试（15 个）"]
    Core --> RK
    T --> Core
  end
  subgraph App["ShopList 应用（iOS）"]
    SD["SceneDelegate<br/>创建唯一的 store"]
    VC["ShopListViewController<br/>（UIKit）"]
    SV["SummaryView<br/>（SwiftUI）"]
    SD --> VC
    SD --> SV
  end
  App --> Pkg
```

领域逻辑**没有导入 UIKit 或 SwiftUI**，所以全部都能在 Mac 上用 `swift test` 构建和测试。只有渲染部分放在应用 target 里。

---
← [02 · Redux 是什么，又不是什么](02-what.md) · 下一篇 → [04 · 贯穿示例：ShopList（英文）](../04-running-example.md)
