# 05.5b · 番外：为什么用 Middleware，而不是 Effect？

> 英文原文：[5.5b — Sidebar: Why Middleware, Not Effects?](../../05-deep-dives/05a-middleware-vs-effects.md)
>
> **你在哪里：**[05.5 Middleware](05-middleware.md) 的配套番外。
> **读完本篇你会知道：**让 reducer 保持纯净的两种做法（把副作用放在 reducer **外面**的 middleware 里，或者让 reducer **返回** effect）；用 effect 重写后的 ShopList 是什么样子；本系列为什么选择 middleware；以及在真实项目里该选哪一种。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| TCA | The Composable Architecture | 可组合架构（Point-Free 出品的 Swift 库） |
| JS | JavaScript | JavaScript 脚本语言 |
| I/O | Input/Output | 输入/输出（网络、磁盘等外部交互） |
| API | Application Programming Interface | 应用程序编程接口 |
| UI | User Interface | 用户界面 |
| ID | Identifier | 标识符 |

## 简短的回答

两种做法解决的是同一个问题：**reducer 必须是纯函数，但应用必须做 I/O（Input/Output，输入/输出）。**区别只在于把 I/O 放在哪里。

| | Middleware（经典 Redux、ReSwift、本系列） | Effect（Elm、TCA（The Composable Architecture，可组合架构）、redux-loop） |
|---|---|---|
| I/O 放在哪里 | 放在**包裹** `dispatch` 的函数里，和 reducer 分开 | 放在 reducer 与新状态**一起返回**的那个值里 |
| reducer 签名 | `(State, Action) -> State` | `(inout State, Action) -> Effect<Action>` |
| 谁决定"这个 action 要触发那个请求"？ | middleware，通过观察经过的 action | 该 action 在 reducer 里对应的 `case`，就在同一个 `switch` 中 |

本系列选择 middleware，有三个原因：

1. **它忠于出发点。**Accenture 那篇文章，和 JavaScript（JS）里的 Redux、iOS 上的 ReSwift 一样，用的都是经典的 `(State, Action) -> State` reducer 外加一圈 middleware。本系列的目标就是把这套设计亲手搭出来。
2. **它让核心最小。**只返回状态的 reducer 是最容易先学会的东西。Effect 从第一天起就多出一个返回值，还要回答"依赖怎么注入"的问题。
3. **middleware 天生适合横切关注点**，比如日志、埋点统计、崩溃面包屑：这些逻辑想看到**每一个** action，又不希望任何 reducer 知道它们的存在。

不过，这个问题值得认真对待。对于"加载列表"这类**功能逻辑**，effect 往往是更好的设计，现代 Swift 架构（尤其是 TCA）也正朝这个方向走。本篇余下部分会说明原因。

## 两种思路从哪里来

*这两种风格是怎么演化出来的？*

```mermaid
flowchart LR
  Elm["Elm 架构<br/>update 返回<br/>(Model, Cmd Msg)"] --> Loop["redux-loop (JS)<br/>reducer 返回<br/>[state, effect]"]
  Elm --> TCA["TCA (Swift, 2020)<br/>reducer 返回<br/>一个 Effect"]
  Redux["Redux (2015)<br/>纯 reducer<br/>+ middleware"] --> Thunk["redux-thunk、<br/>redux-saga、<br/>redux-observable"]
  Redux --> ReSwift["ReSwift (Swift)<br/>reducer + middleware"]
  Redux -. "把 effect 挡在<br/>reducer 之外" .-> Loop
```

"effect 作为返回值"最早出现在 Elm。Redux 刻意把 effect 留在核心之外，只给它们一个扩展点（middleware），由此衍生出一整族 middleware 库。TCA 又把 Elm 的思路带回了 Swift。

## 核心思想：effect 是一份**描述**，而不是已经做了的事

如果 reducer **调用** `service.fetchItems()`，它就不纯了。但如果它**返回一个值**，描述"去调用 `fetchItems()`，把结果发回给我"，它依然是纯的：同样的输入，同样的输出，而且此刻什么都还没发生。reducer 返回之后，由 **store** 去执行这份描述。

```swift
/// 一份异步工作的描述，执行时可以把 action 发回来。
/// 返回它不会执行任何东西；reducer 返回后由 store 执行。
public struct Effect<Action> {
    public let run: (_ send: @escaping @MainActor (Action) -> Void) async -> Void

    public static var none: Effect { Effect { _ in } }

    public static func run(
        _ work: @escaping (_ send: @escaping @MainActor (Action) -> Void) async -> Void
    ) -> Effect {
        Effect(run: work)
    }
}

/// 原地修改状态，**并且**返回接下来要执行的 effect。
public typealias EffectReducer<State, Action> = (inout State, Action) -> Effect<Action>
```

store 反而比 ReduxKit 的更简单，因为不需要拼装链条：

```swift
@MainActor
public final class EffectStore<State, Action>: ObservableObject {
    @Published public private(set) var state: State
    private let reducer: EffectReducer<State, Action>

    public init(initialState: State, reducer: @escaping EffectReducer<State, Action>) {
        self.state = initialState
        self.reducer = reducer
    }

    public func send(_ action: Action) {
        let effect = reducer(&state, action)            // 1. 纯计算：新状态 + 一份描述
        Task { [weak self] in                           // 2. 由 store 执行 effect
            await effect.run { action in self?.send(action) }
        }
    }
}
```

## 用 effect 重写 ShopList

原来承担功能逻辑的两个 middleware，`apiMiddleware` 和 `persistenceMiddleware`，变成了同一个 reducer 里的几个 `case`。纯粹的状态规则（[05.3](03-reducers.md) 里的 `appReducer`）原封不动地复用。

```swift
public struct ShopListEnvironment {          // 依赖，通过注入传入
    public var service: ShopListService
}

public func shopListReducer(_ env: ShopListEnvironment) -> EffectReducer<AppState, AppAction> {
    return { state, action in
        let before = state.list.items
        state = appReducer(state, action)               // 纯粹的状态规则

        switch action {
        case .loadItems:                                // 原来的 apiMiddleware
            return .run { send in
                do {
                    await send(.loadSucceeded(try await env.service.fetchItems()))
                } catch {
                    await send(.loadFailed(error.localizedDescription))
                }
            }

        case .addItem, .toggleItem, .deleteItem, .clearBought:   // 原来的 persistenceMiddleware
            let items = state.list.items
            guard items != before else { return .none }
            return .run { _ in try? await env.service.save(items) }

        case .setFilter, .loadSucceeded, .loadFailed:
            return .none
        }
    }
}
```

`loggingMiddleware` 没法写成某个 `case`，因为它关心的是**每一个** action。在 effect 风格里，它变成一个**高阶 reducer**，也就是包裹另一个 reducer 的函数：

```swift
public func logging<State, Action>(
    _ reducer: @escaping EffectReducer<State, Action>,
    log: @escaping (String) -> Void = { print($0) }
) -> EffectReducer<State, Action> {
    return { state, action in
        log("→ \(action)")
        let effect = reducer(&state, action)
        log("  = \(state)")
        return effect
    }
}

let store = EffectStore(
    initialState: AppState(),
    reducer: logging(shopListReducer(ShopListEnvironment(service: FakeShopListService())))
)
```

这其实就是换了个形式的 middleware。不管用哪种架构，横切关注点天生就想要"包裹"。

> 以上代码都已针对示例中的 `ShopListCore` 编译并测试通过（Swift 6.2）：一个测试手动执行 effect，另一个通过 store 执行。

## 同一个 `.loadItems`，并排对照

*两种风格里，"加载"的逻辑分别放在哪里？*

```mermaid
sequenceDiagram
  participant V as View
  participant MW as apiMiddleware
  participant R as Reducer
  participant ES as EffectStore
  participant ER as Effect reducer
  Note over V,R: Middleware 风格：<br/>逻辑分在两处
  V->>MW: dispatch(.loadItems)
  MW->>R: next(.loadItems)
  R-->>MW: isLoading = true
  MW->>MW: 发现是 .loadItems，<br/>启动 Task
  Note over V,ER: Effect 风格：<br/>逻辑在同一个 case
  V->>ES: send(.loadItems)
  ES->>ER: reducer(&state, .loadItems)
  ER-->>ES: isLoading = true<br/>+ Effect.run { fetch }
  ES->>ES: 执行返回的 effect
```

用 middleware 时，想知道 `.loadItems` 做了什么，你得读 `listReducer`（状态），**还得**在每个 middleware 里搜索 `.loadItems`（I/O）。用 effect 时，一个 `case .loadItems:` 就讲完了全部。

## 详细对比

| 关注点 | Middleware | Effect |
|---|---|---|
| **局部性** | 状态变化在 reducer 里，I/O 在 middleware 文件里：同一个 action 的逻辑被拆开 | 状态变化和 I/O 在同一个 `case` 里，不用到处找 |
| **显式性** | 任何 middleware 都能悄悄响应任何 action。新加一个 middleware，老的 action 就多了新行为 | reducer 的返回值列出了接下来会发生的一切 |
| **吞掉 / 改写 action** | 可以（不调 `next` 直接 `return`）；很强大，但控制流是隐藏的 | 做不到：每个 action 都会到达 reducer |
| **顺序敏感** | `[logging, api, persistence]` 的顺序很重要（[05.5](05-middleware.md)） | 没有链条，也就没有顺序可以弄错 |
| **测试** | 用桩服务搭一个 store，dispatch，再等待状态（[05.8](08-testing.md)） | 直接调用 reducer：同步断言状态，再手动执行返回的 effect，断言它发出的 action。不需要 store |
| **取消** | 临时方案：在 middleware 里自己保存 `Task` 句柄 | 有天然的位置：effect 可以带 ID（Identifier，标识符）（TCA：`.cancellable(id:)`、`.cancel(id:)`） |
| **组合** | middleware 是全局的，功能模块无法给它划定作用域 | effect 随 reducer 一起映射：子功能的 `Effect<ChildAction>` 通过 `pullback`/`Scope` 映射成 `Effect<AppAction>` |
| **依赖** | 创建 middleware 时捕获 | 传给 reducer（一个 *environment*，或 TCA 的 `@Dependency`） |
| **横切关注点**（日志、埋点） | ✅ 天然适合 | 用高阶 reducer 包裹；可行，但本质上又回到了 middleware 的思路 |
| **学习曲线** | 最低：reducer 仍是 `(S, A) -> S` | 更高：`inout`、`Effect` 类型、environment |
| **库代码量** | 约 120 行（ReduxKit） | 基础版相当；生产级能力（取消、测试、作用域）正是 TCA 提供的 |

## 两种风格如何测试 `.loadItems`

**Middleware** 需要一个 store、真实的链条和一个 expectation，因为 I/O 只在 `dispatch` 内部发生：

```swift
let store = makeShopListStore(service: StubService(result: .success(items)), log: { _ in })
let done = expectation(description: "loaded")
let sub = store.subscribe { if !$0.list.items.isEmpty { done.fulfill() } }
store.dispatch(.loadItems)
await fulfillment(of: [done], timeout: 1)
```

**Effect** 把测试拆成纯计算部分和异步部分，而且不需要 store：

```swift
var state = AppState()
let effect = reducer(&state, .loadItems)
XCTAssertTrue(state.list.isLoading)             // 纯计算部分，同步断言

var sent: [AppAction] = []
await effect.run { sent.append($0) }           // 异步部分，手动执行
XCTAssertEqual(sent, [.loadSucceeded(bread)])
```

TCA 的 `TestStore` 更进一步：如果 effect 发出了你没有断言的 action，或者测试结束时 effect 还在运行，测试就会失败。

## 到底该用哪一种？

*这类工作该用 middleware 还是 effect？*

```mermaid
flowchart TD
  Q1{"这个副作用属于<br/>某个功能的<br/>某个 action 吗？"} -- "是（加载、保存、<br/>提交、搜索）" --> E["由该 reducer case<br/>返回 Effect"]
  Q1 -- "否，它适用于<br/>每一个 action" --> M["Middleware 或<br/>高阶 reducer<br/>（日志、埋点）"]
  E --> Q2{"功能很多、<br/>需要取消、<br/>需要穷尽测试？"}
  Q2 -- 是 --> TCA["直接采用 TCA，<br/>不要自己造"]
  Q2 -- 否 --> Own["自己写一个小的<br/>EffectStore 就够了"]
```

我的建议：

- **学习 Redux，或者小型应用：**像本系列一样从 middleware 开始。你能清楚地看到 store 的运作机制，类型也更少。
- **逐渐变大、有真实功能逻辑的应用：**把功能相关的 I/O 移到 effect 里，middleware（或包裹式 reducer）只留给日志和埋点。大多数成熟的 Redux 风格代码库最终都会走到这种混合形态。
- **大型 SwiftUI 应用：**直接用 TCA。它就是 effect 模型，而且取消、依赖注入、作用域划分和 `TestStore` 都已经做好并有人维护。

两者与其说是对手，不如说是对"I/O 该放在哪里？"这个问题的两种回答，各自适合不同类型的 I/O：middleware 适合横跨所有 action 的工作，effect 适合只属于某一个 action 的工作。

---
← [05.5a · 番外：用 TypeScript 类比理解 Swift 的 Middleware](05a-middleware-typescript-analogy.md) · 下一篇 → [05.6 · 接入 UIKit](06-connecting-uikit.md) · [概念地图](../03-concept-map.md)
