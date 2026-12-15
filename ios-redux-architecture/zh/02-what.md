# 02 · Redux 是什么，又不是什么

> 英文原文：[Part 2 — What Redux Is (and Isn't)](../02-what.md)
>
> **你在哪里：**第二阶段，定义与边界。
> **读完本篇你会知道：**一句话定义，三大原则，Redux *不*管哪些事，以及它和 MVC、MVVM、ReSwift、TCA 的关系。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UDF | Unidirectional Data Flow | 单向数据流 |
| MVC | Model-View-Controller | 模型-视图-控制器 |
| MVVM | Model-View-ViewModel | 模型-视图-视图模型 |
| TCA | The Composable Architecture | 可组合架构 |
| VC | View Controller | 视图控制器 |
| UI | User Interface | 用户界面 |

## 2.1 一句话定义

**Redux 是这样一种模式：整个应用的状态是一个值，由一个 store 持有；修改它的唯一办法是派发一个 action，再由一个纯函数 reducer 把它变成下一个状态。**

它是一种*模式*，不是框架。ShopList 用到的整个库大约只有 120 行代码（[5.4](05-deep-dives/04-store.md)）。

## 2.2 三大原则

| 原则 | 含义 | 在 Swift 里 |
|---|---|---|
| **单一数据源** | 应用的所有状态都在同一个 store 的同一棵树里 | `struct AppState`，一个 `Store<AppState, AppAction>` 实例 |
| **状态只读** | 不能给状态赋值，只能用 action 描述一次变化 | `public private(set) var state`，唯一的入口是 `dispatch(_:)` |
| **用纯函数修改** | `(State, Action) -> State`，没有副作用，相同输入总得到相同输出 | `func appReducer(_ state: AppState, _ action: AppAction) -> AppState` |

Swift 对这三条都有帮助：`struct` 带来值语义（各个副本互不影响），带关联值的 `enum` 能精确描述 action，`private(set)` 则强制状态只读。

## 2.3 单向数据流

*数据往哪个方向走？*（这就是 UDF，Unidirectional Data Flow，单向数据流。）

```mermaid
flowchart LR
  A["Action"] --> D["dispatch"] --> M["Middleware"] --> R["Reducer"] --> S["状态"] --> V["视图"] --> A
```

图里没有从视图指回状态的箭头。视图不能写 `state.items.append(...)`；它只能发出一个 action，然后等新状态传回来。正是这个单向的环，让每一次变化都有迹可循。

## 2.4 边界：Redux *不是*什么

| Redux 不是…… | 因为…… |
|---|---|
| UI 框架 | 它什么都不画，渲染仍由 UIKit 或 SwiftUI 负责 |
| 网络层或持久化层 | 它只给副作用一个安身之处（middleware）；`URLSession` 和文件读写的代码还得你自己写 |
| 视图局部状态的替代品 | 文本框的光标位置、滚动偏移量通常留在视图里（见 [7.3](07-next-steps.md#73-局部状态与全局状态)） |
| 导航系统 | 你*可以*把导航放进状态，但 Redux 本身没有规定怎么做 |
| 免费的 | 每个事件都要变成一个 action 和一个 reducer 分支：小应用的代码会变多 |

## 2.5 和你熟悉的架构对比

| | MVC | MVVM | Redux |
|---|---|---|---|
| 数据归谁？ | 每个视图控制器（或它持有的模型） | 每个 view model | **同一个 store** |
| 数据怎么变？ | 到处都能直接修改 | view model 的方法 | **`dispatch(action)` → reducer** |
| 视图怎么更新？ | 手动刷新、delegate、通知 | 绑定（Combine、闭包、`@Published`） | **订阅 store，按整个状态渲染** |
| 副作用 | 在视图控制器里 | 在 view model 或服务里 | **Middleware** |
| 跨页面同步 | 你自己解决 | 你自己解决 | **自动：状态是同一份** |
| 测试单元 | 难（需要 UI） | view model | **Reducer（纯函数）**和 middleware |

Redux 和 MVVM 可以结合：view model 订阅 store，把 `AppState` 变成可以直接显示的字符串。[Commencis 的文章](https://medium.com/commencis/using-redux-with-mvvm-on-ios-18212454d676)展示了这种风格。本系列让视图直接连接 store，好让 Redux 的各个部分一目了然。

## 2.6 自己写，还是用库

| 选择 | 你得到什么 | 适合什么情况 |
|---|---|---|
| **自己写 store**（本系列） | 约 120 行你完全看得懂的代码；没有依赖 | 学习；中小型应用；想自己掌控的团队 |
| **[ReSwift](https://github.com/ReSwift/ReSwift)** | 成熟的 Redux 移植：store、middleware、支持 `select` 和 `skipRepeats` 的订阅 | 想用经典 Redux，又不想自己写 |
| **[TCA](https://github.com/pointfreeco/swift-composable-architecture)** | 类似 Redux 的核心，外加副作用、依赖注入、导航和测试工具，围绕 SwiftUI 构建 | 大型 SwiftUI 应用；愿意采用一个框架 |

自己动手写 store 学到的一切，换到这两个库上同样适用。

---
← [01 · 为什么要在 iOS 上用 Redux](01-why.md) · 下一篇 → [03 · 概念地图](03-concept-map.md)
