# 00 · iOS Redux 架构实战：系列导读

> 英文原文：[Redux on iOS: An Implementation Series](../00-overview.md)
>
> **你在哪里：**这是一个系列的入口。本系列讲的是不借助第三方库，用 Swift 亲手把 Redux 架构落地到 iOS 应用里。
> **读完本篇你会知道：**整个领域的地图、推荐的阅读顺序，以及每篇文章都会回头引用的示例应用 ShopList。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| MVC | Model-View-Controller | 模型-视图-控制器 |
| MVVM | Model-View-ViewModel | 模型-视图-视图模型 |
| API | Application Programming Interface | 应用程序编程接口 |
| UDF | Unidirectional Data Flow | 单向数据流 |
| TCA | The Composable Architecture | 可组合架构（Point-Free 出品的 Swift 库） |
| SPM | Swift Package Manager | Swift 包管理器 |
| JS | JavaScript | JavaScript 脚本语言 |

Redux 由 Dan Abramov 和 Andrew Clark 于 2015 年创建，最初是一个 JavaScript（JS）库，大家熟悉它多半是因为 Web 上的 React。Accenture iX Turkey 的文章 [*Redux Architecture in iOS Applications*](https://medium.com/accenture-ix-turkey/redux-architecture-in-ios-applications-ed7fa1b418ff) 说明了同样的思路也适用于 iOS：**用户操作交给一个 store，reducer 算出新的状态，再通知视图刷新。** 那篇文章手写了一个小型 Redux 库，结论相当谨慎：Redux 在 iOS 上并不常见，它在某些方面有帮助，但未必是每个应用的最佳选择。

本系列沿着那篇文章的提纲往深处走：一行一行地把库写出来，**同时接入 UIKit 和 SwiftUI**，用 middleware 处理网络请求和持久化，给每一层写测试，最后坦率地讨论什么时候*不该*用它。

## 系列目录

| # | 文章 | 回答的问题 |
|---|---|---|
| 1 | [为什么要在 iOS 上用 Redux](01-why.md) | 一个典型 iOS 应用的状态会出什么问题？ |
| 2 | [Redux 是什么，又不是什么](02-what.md) | 规则有哪些？它和 MVC、MVVM 有什么不同？ |
| 3 | [概念地图](03-concept-map.md) | State、Action、Reducer、Store、Middleware、Subscriber、Selector：谁负责什么？ |
| 4 | [贯穿示例：ShopList](04-running-example.md) | 一次真实的使用过程是什么样的？ |
| 5.1 | [State：整个应用只有一个值](05-deep-dives/01-state.md) | 如何把应用状态建模成一个 Swift 值？ |
| 5.2 | [Action：所有可能发生的事](05-deep-dives/02-actions.md) | 为什么用 `enum`？ID 和时间戳从哪里来？ |
| 5.3 | [Reducer：纯函数的状态转换](05-deep-dives/03-reducers.md) | 如何编写、拆分和组合 reducer？ |
| 5.4 | [Store：从零开始构建](05-deep-dives/04-store.md) | `dispatch` 到底做了什么？订阅是怎么工作的？ |
| 5.5 | [Middleware：副作用与异步](05-deep-dives/05-middleware.md) | 网络请求、日志和保存该放在哪里？ |
| 5.5a | [番外：用 TypeScript 类比理解 Swift 的 Middleware](05-deep-dives/05a-middleware-typescript-analogy.md) | 熟悉 Redux/TS 的人如何一眼看懂 Swift 版 middleware？ |
| 5.5b | [番外：为什么用 Middleware，而不是 Effect？](05-deep-dives/05a-middleware-vs-effects.md) | 为什么不像 Elm 和 TCA 那样让 reducer 返回 effect？ |
| 5.6 | [接入 UIKit](05-deep-dives/06-connecting-uikit.md) | 视图控制器如何订阅、渲染和派发？ |
| 5.7 | [接入 SwiftUI](05-deep-dives/07-connecting-swiftui.md) | 同一个 store 如何驱动 SwiftUI 视图？ |
| 5.8 | [测试 Redux 应用](05-deep-dives/08-testing.md) | 如何测试 reducer、middleware 和 store？ |
| 6 | [完整演练](06-walkthrough.md) | 一次点击，以完整深度穿过每一层 |
| 7 | [陷阱、权衡与下一步（英文）](../07-next-steps.md) | 常见错误、性能、ReSwift 与 TCA，以及什么时候不该用 Redux |

**交互演示：**[`demo/redux-flow.html`](../demo/redux-flow.html) 让你派发 ShopList 的 action，一步步观察每个 action 如何依次经过 middleware、reducer、新状态，以及两个订阅了它的页面。在浏览器里打开即可（如果在 GitHub 上看，GitHub 只显示 HTML 源码，需要先下载）。

**示例代码：**[`sample/`](../sample/README.md) 包含：
- **ReduxKit**，一个 Swift 包，里面是手写的 Redux 库（约 120 行代码）和 ShopList 的领域逻辑，外加 15 个测试（`swift test`）。
- **ShopList**，一个 iOS 应用，有一个 UIKit 列表页和一个 SwiftUI 汇总页，两者共享**同一个** store。

## 一张图看全貌

*iOS 上的 Redux 由哪些部分组成，又怎么分组？*

```mermaid
mindmap
  root((iOS 上的 Redux))
    要解决的问题
      状态散落在<br/>各个视图控制器
      页面之间不同步
      bug 难以追踪
      副作用混在<br/>UI 代码里
    三大原则
      单一数据源
      状态只读
      用纯函数修改
    构成要素
      State
        一个 Swift 结构体
      Action
        事件的枚举
      Reducer
        状态加 action<br/>得到新状态
      Store
        持有状态、<br/>派发、通知
      Middleware
        日志、网络、保存
      Selector
        派生值
    接入视图
      UIKit 订阅与渲染
      SwiftUI<br/>ObservableObject
    贯穿示例
      ShopList 购物清单
      UIKit 列表标签页
      SwiftUI 汇总标签页
      带延迟的模拟服务器
    权衡
      样板代码
      全局更新的性能
      ReSwift 与 TCA
```

## 一段话讲清核心思想

应用的所有数据都放在**一个值**里，也就是**状态（state）**，由**一个对象**持有，也就是 **store**。视图从不直接修改这些数据，而是**派发 action**：对「发生了什么」的简单描述（「用户勾选了牛奶」）。store 先让每个 action 依次经过一串 **middleware**，它们可以记日志、请求服务器或写入磁盘；然后再交给 **reducer**，一个根据当前状态和 action 计算出下一个状态的纯函数。接着 store 通知每一个**订阅者（subscriber）**，各个视图根据新状态重新渲染自己。数据只朝一个方向流动：**视图 → action → middleware → reducer → 状态 → 视图**，所以每一次变化都只有一个入口，可以记录、重放和测试。

```mermaid
flowchart LR
  V["视图<br/>（UIKit 或 SwiftUI）"] -- "dispatch(action)" --> M["Middleware 链<br/>（日志、网络、保存）"]
  M -- "next(action)" --> R["Reducer<br/>（纯函数）"]
  R -- "新状态" --> S[("Store.state")]
  S -- "通知订阅者" --> V
  M -. "异步结果：<br/>dispatch(另一个 action)" .-> M
```

## 参考资料

- Accenture iX Turkey，[*Redux Architecture in iOS Applications*](https://medium.com/accenture-ix-turkey/redux-architecture-in-ios-applications-ed7fa1b418ff)（本系列的出发点）
- [Redux 官方文档：核心概念与三大原则](https://redux.js.org/understanding/thinking-in-redux/three-principles)
- Kodeco，[*Advanced iOS App Architecture*，第 6 章：Redux](https://www.kodeco.com/books/advanced-ios-app-architecture/v3.0/chapters/6-architecture-redux)
- [ReSwift](https://github.com/ReSwift/ReSwift)，最知名的 Swift Redux 库
- [Introduction of Redux architecture for iOS: Pros and cons](https://medium.com/swiftly-tech/introduction-of-redux-architecture-for-ios-pros-and-cons-efa93287f0bf)

---
下一篇 → [01 · 为什么要在 iOS 上用 Redux](01-why.md)
