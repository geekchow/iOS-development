# 07 · 陷阱、权衡与下一步：什么时候该用 Redux，什么时候不该

> 英文原文：[Part 7 — Pitfalls, Trade-offs & Next Steps](../07-next-steps.md)
>
> **你在哪里：**实战附录，也是本系列的收官篇。
> **读完本篇你会知道：**每一类代码该放在哪里、最常见的错误、性能瓶颈与对策、Redux 实打实的优缺点、什么时候改用 ReSwift 或 TCA，以及一组基于 ShopList 的练习。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| VC | View Controller | 视图控制器 |
| UI | User Interface | 用户界面 |
| ID | Identifier | 标识符 |
| UUID | Universally Unique Identifier | 通用唯一标识符 |
| TCA | The Composable Architecture | 可组合架构（Point-Free 出品的框架） |
| MVC | Model–View–Controller | 模型—视图—控制器 |
| MVVM | Model–View–ViewModel | 模型—视图—视图模型 |

## 7.1 这段代码该放哪儿？

前面六篇把每个部件拆开讲过了，真正写代码时最常冒出来的问题却很朴素：**这一行该写在哪里？**下面这张表就是答案速查。

| 我想要…… | 放在 |
|---|---|
| 描述应用「知道」什么 | `AppState`（每个功能一个切片） |
| 描述「发生了」什么 | `AppAction` 的一个 case |
| 生成 ID（Identifier，标识符）、读取当前日期 | action creator，在 `dispatch` 之前 |
| 决定数据如何变化、校验输入 | reducer |
| 计算数量、过滤后的列表、展示用的字符串 | selector（state 上的计算属性） |
| 调用服务器、保存、埋点统计 | middleware（把结果作为一个新 action 派发出去） |
| 在 UIKit 里展示数据 | VC（View Controller，视图控制器）里的 `render(_ state:)`，由 `subscribe` 调用 |
| 在 SwiftUI 里展示数据 | `body`，读取 `store.state` |
| 处理一次点击 | 在处理函数里调用 `store.dispatch(…)`，除此之外什么都不做 |
| 保存正在输入的文字、滚动偏移量 | 视图的局部状态（`@State`，或 VC 的一个属性） |

## 7.2 常见陷阱

这些坑几乎每个刚上手 Redux 的人都会踩一遍。症状往往离病因很远，所以按「症状 → 病因 → 解法」列出来，排查时直接对号入座：

| 陷阱 | 症状 | 解法 |
|---|---|---|
| 点击处理函数里既直接改 UI（User Interface，用户界面），又走 state | UI 和 state 对不上 | 只派发；让 `render` 去更新 UI |
| reducer 里有副作用 | 测试里网络请求重复发出；无法重放 | 挪到 middleware |
| reducer 里调用 `UUID()` / `Date()` | 测试结果不确定 | 交给 action creator |
| 订阅没有保存下来 | 页面只渲染一次，之后再也不更新 | `subscription = store.subscribe…` |
| `subscribe` 里强引用 `self` | VC 泄漏，离开页面后还在渲染 | `[weak self]` |
| 到处都是 `setSomething` 这类 action | 逻辑跑进了视图；Redux 沦为一个全局变量 | 按「发生了什么事件」给 action 命名 |
| middleware 用同一个 action 调用 `dispatch` | 死循环 | 用 `next(action)` |
| 异步结果覆盖了用户更新的编辑 | 商品凭空消失，加载途中的一次保存还会覆盖服务器数据（见[第 6 篇](06-walkthrough.md)） | 在 reducer 里合并、忽略过期响应，或者在首次加载完成前不做持久化 |
| 什么都塞进 store，连文本框草稿也不放过 | 每敲一个键就一个 action，又慢又吵 | 短暂的 UI 状态留在本地 |

## 7.3 局部状态与全局状态

不是所有东西都该进 store。一个好用的判断标准是：**「我会希望这个值出现在 bug 报告里吗？」**会，就放全局；不会，就留在视图里。

| 全局（store） | 局部（视图） |
|---|---|
| 商品、用户、购物车、设置 | 正在输入的文字（提交之前） |
| 其他页面也要显示的加载/错误状态 | 这个折叠组是不是展开着？ |
| 当前选中的筛选条件（如果切换页面后还要保留） | 滚动位置、焦点、动画进度 |

## 7.4 性能

每个 action 都会跑一遍完整的 reducer、通知所有订阅者、让所有观察 store 的 SwiftUI 视图失效。在 state 规模适中时，每秒几百个 action 也毫无压力。问题出在三种情况：state 非常大、action 非常频繁（拖拽、输入、定时器），或者订阅者非常多。

| 问题 | 对策 |
|---|---|
| 订阅者为无关的变化白白干活 | `store.subscribe(select: \.slice)` 跳过重复值（[5.6](05-deep-dives/06-connecting-uikit.md)） |
| 每个 action 都 `reloadData()` | 先比较再刷新；改用 diffable data source |
| 每个 SwiftUI 视图都重新求值 | 只把需要的值往下传，或者使用限定范围的 view store（[5.7](05-deep-dives/07-connecting-swiftui.md)） |
| 每次渲染都跑昂贵的 selector（给 1 万个商品排序） | 记忆化：以输入切片为键缓存结果 |
| 拖拽的每一帧都派发一个 action | 手势状态留在本地；在 `.ended` 时只派发一次 |
| 巨大的数组被复制 | 写时复制（copy-on-write）让复制在真正修改之前几乎零成本；对于特别大的集合，改存以 ID 为键的字典 |

## 7.5 优缺点，实话实说

Accenture 那篇文章的结论很克制：Redux 在 iOS 上并不是主流做法，它在某些方面有用，但算不上明显的最佳选择。其他文章（比如 [Swiftly Tech 的优缺点分析](https://medium.com/swiftly-tech/introduction-of-redux-architecture-for-ios-pros-and-cons-efa93287f0bf)）也持相同看法。下面是 ShopList 这个例子实际呈现出来的利弊：

| ✅ 优点 | ❌ 缺点 |
|---|---|
| 唯一数据源：各个页面不可能互相矛盾 | 代码更多：一个新功能需要 state + action + reducer 分支 + UI |
| 每一次变化都有日志、可以重放 | 对 iOS 开发者来说不如 MVC（Model–View–Controller，模型—视图—控制器）/MVVM（Model–View–ViewModel，模型—视图—视图模型）熟悉；资料也更少 |
| reducer 和 selector 测起来毫不费力 | 全局更新有性能开销，除非你加上 selection |
| 副作用被隔离在 middleware 里 | 一个异步流程被拆成好几个 action，读起来可能有点绕 |
| 能同时服务 UIKit 和 SwiftUI | 容易用过头（什么都往 store 里塞） |
| 不需要任何依赖（约 120 行） | 手写的 store 缺少 TCA（The Composable Architecture，可组合架构）提供的工具：依赖注入、穷尽式测试 store、导航 |

## 7.6 什么时候用（以及什么时候别用）

*这个应用该不该用 Redux？*

```mermaid
flowchart TD
  Q1{"多个页面会共享<br/>并编辑同一份<br/>数据吗？"} -- 否 --> MVVM["MVVM 或纯 SwiftUI<br/>就够了"]
  Q1 -- 是 --> Q2{"bug 大多是<br/>「怎么就进了<br/>这个状态」吗？"}
  Q2 -- 否 --> Shared["一个共享的<br/>可观察模型<br/>可能就够了"]
  Q2 -- 是 --> Q3{"以 SwiftUI 为主、<br/>团队规模大、<br/>能接受框架？"}
  Q3 -- 是 --> TCA["TCA"]
  Q3 -- 否 --> Q4{"想掌控<br/>每一行代码？"}
  Q4 -- 是 --> Hand["手写 store<br/>（本系列）"]
  Q4 -- 否 --> RS["ReSwift"]
```

一句话概括：Redux 解决的是「多处共享、多处修改的状态难以追踪」这一类问题。如果你的应用没有这个痛点，它带来的额外结构就只是成本。

## 7.7 继续深入

| 主题 | 思路 |
|---|---|
| **ReSwift** | 把 ReduxKit 换成 ReSwift：`Store<AppState>(reducer:state:middleware:)`，action 遵循 `Action` 协议，VC 遵循 `StoreSubscriber` |
| **TCA** | 把 ShopList 重写成一个 TCA feature：`@Reducer struct ShopList`，用 `Effect.run` 代替 middleware（见 [5.5b](05-deep-dives/05a-middleware-vs-effects.md)），用 `TestStore` 做穷尽式测试 |
| **时间旅行** | 在一个调试用 middleware 里记录 `(action, state)` 对，再加一个滑块在它们之间跳转 |
| **启动时恢复持久化状态** | 让 `AppState` 遵循 `Codable`，进入后台时编码保存，启动时解码作为 `initialState` |
| **把导航放进 state** | 加一个 `var route: Route?`，由根 VC 或 `NavigationStack` 负责渲染它 |
| **并发** | 打开 Swift 6 语言模式，把 `Middleware` 显式标注为 `@MainActor`/`Sendable` |

## 7.8 ShopList 练习

纸上得来终觉浅。下面六道题都能在 [`sample/`](../sample/) 的 ShopList 上直接动手，难度大致递增：

1. 新增 `case renameItem(id: UUID, name: String)`。留意一下：`persistenceMiddleware` 不用改任何代码就能保存重命名。
2. 修复[第 6 篇](06-walkthrough.md)里提到的「加载 vs. 添加」竞态：在 `.loadSucceeded` 里合并商品。先写测试。
3. 写一个统计 `.toggleItem` 次数的埋点 middleware，并为它写测试。
4. 用 `store.binding(\.filter, send: AppAction.setFilter)` 给 `SummaryView` 加一个筛选 `Picker`，然后看着 UIKit 那边的分段控件跟着一起变。
5. 让 `FakeShopListService` 随机失败，并在两个标签页上都显示 `errorMessage`。
6. 用 diffable data source 替换 `reloadData()`，让勾选操作带上动画。

## 结语

到这里，「iOS Redux 架构实战」系列就全部结束了。从「为什么需要 Redux」出发，我们手写了一个约 120 行的 store，逐个拆解了 state、action、reducer、middleware，把它同时接进 UIKit 和 SwiftUI，再用测试和一次完整演练把所有环节串了起来。希望读完之后，无论你最终选择手写 store、ReSwift、TCA，还是干脆不用 Redux，都是一个知道自己在权衡什么的决定。

---
← [06 · 完整演练](06-walkthrough.md) · [返回系列导读](00-overview.md)
