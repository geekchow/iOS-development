# 05.8 · 测试 Redux 应用：三层测试与不靠 sleep 的异步验证

> 英文原文：[5.8 — Testing a Redux App](../../05-deep-dives/08-testing.md)
>
> **你在哪里：**8 篇深入专题中的最后一篇。**对应示例步骤：**全部。
> **读完本篇你会知道：**一个 Redux 应用需要哪三层测试，ShopList 的 15 个测试分别落在哪一层，以及怎样在不 `sleep` 的前提下测试异步 middleware。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| ID | Identifier | 标识符 |

## 为什么 Redux 应用好测
Redux 把几乎全部逻辑都推进了纯函数（reducer、selector），外加少量小巧、可注入的副作用函数（middleware）。这两类东西都不需要模拟器、不需要窗口，也不需要视图控制器。ShopList 的测试直接在 macOS 上用 `swift test` 运行，总耗时远不到一秒。

*哪些部分需要哪一类测试？*

```mermaid
flowchart TB
  subgraph Pure["纯函数：输入 → 输出"]
    R["Reducer"]
    Sel["Selector"]
  end
  subgraph Wired["接线：真实 Store + 桩"]
    St["Store<br/>（订阅、顺序）"]
    MW["Middleware<br/>（异步、日志）"]
  end
  subgraph UI["UI（可选）"]
    Snap["快照测试 / UI 测试"]
  end
  Pure --> Wired --> UI
```

绝大多数测试应该落在最上面那一层：它们成本最低，抓到的问题也最多。

## 第一层：reducer 与 selector
不需要 store，不需要 mock，也不需要 `async`。给一个状态和一个 action，然后对结果做断言。

```swift
func testToggleFlipsOnlyTheMatchingItem() {
    let eggs = ShopItem(id: UUID(), name: "Eggs")
    let start = AppState(list: ListState(items: [ShopItem(id: milkID, name: "Milk"), eggs]))
    let state = appReducer(start, .toggleItem(id: milkID))
    XCTAssertTrue(state.list.items[0].isBought)
    XCTAssertEqual(state.list.items[1], eggs)
}

func testLoadLifecycle() {
    var state = appReducer(AppState(), .loadItems)
    XCTAssertTrue(state.list.isLoading)
    state = appReducer(state, .loadFailed("Offline"))
    XCTAssertFalse(state.list.isLoading)
    XCTAssertEqual(state.list.errorMessage, "Offline")
    state = appReducer(state, .loadItems)
    XCTAssertNil(state.list.errorMessage)
}
```

由于新商品的 ID 来自 action 本身（见 [05.2](02-actions.md)），`testAddItemAppendsTrimmedName` 可以对结果做**精确**断言，连 ID 都能比对。

## 第二层：store 与 middleware

### 订阅
```swift
func testSubscriberGetsCurrentStateThenEveryChange() {
    let store = Store(initialState: AppState(), reducer: appReducer)
    var seen: [Int] = []
    let subscription = store.subscribe { seen.append($0.list.items.count) }

    store.dispatch(.add("Milk"))
    store.dispatch(.add("Eggs"))
    XCTAssertEqual(seen, [0, 1, 2])            // immediate call + one per action

    subscription.cancel()
    store.dispatch(.add("Tea"))
    XCTAssertEqual(seen, [0, 1, 2])            // nothing after cancel
}
```

订阅时先立即收到一次当前状态，之后每个 action 一次；取消订阅后就再也收不到。

### Middleware 的执行顺序
用一个追踪型 middleware 记录它相对 reducer 的运行时机：
```swift
XCTAssertEqual(trace, ["A before", "B before", "reducer", "B after", "A after"])
```

外层的 middleware 先进后出，把内层和 reducer 整个包在中间，这正是 [05.5](05-middleware.md) 里讲的链式顺序。

### 不用 `sleep` 测试异步 middleware
注入一个桩（stub）service，然后用「订阅 + expectation」的组合，去等待你预期的那个**状态**：

```swift
struct StubService: ShopListService {
    var result: Result<[ShopItem], Error>
    func fetchItems() async throws -> [ShopItem] { try result.get() }
    func save(_ items: [ShopItem]) async throws {}
}

func testLoadItemsSuccess() async {
    let items = [ShopItem(id: UUID(), name: "Bread")]
    let store = makeShopListStore(service: StubService(result: .success(items)), log: { _ in })

    let done = expectation(description: "loaded")
    var states: [ListState] = []
    let subscription = store.subscribe { state in
        states.append(state.list)
        if !state.list.items.isEmpty { done.fulfill() }
    }

    store.dispatch(.loadItems)
    await fulfillment(of: [done], timeout: 1)

    XCTAssertEqual(states.map(\.isLoading), [false, true, false])  // the whole history
    XCTAssertEqual(store.state.list.items, items)
    subscription.cancel()
}
```

对 `states.map(\.isLoading)` 的断言检查的是 UI 看到的**状态序列**：空闲、加载中、已加载。这是一个 UI 层面的保证，却完全不需要任何 UI 就证明了。

测试里用的是 `makeShopListStore`，也就是应用自己用的那个工厂函数，所以测试跑的是真实的 middleware 链。

## 第三层：UI
逻辑已经在前两层覆盖了，UI 测试只需证明 `render` 能把状态正确映射成视图。有两种低成本做法：
- **快照测试：**用一个 `initialState` 为特定状态的 store 创建 VC（View Controller，视图控制器），然后拍快照。每一种页面状态（加载中、出错、空列表、满列表）都只需一行准备代码。
- **SwiftUI 预览：**`SummaryView().environmentObject(makeShopListStore(service: FakeShopListService(), initialState: .sample))`。

## 运行测试

```bash
cd ios-redux-architecture/sample/ReduxKit
swift test
```

```
Test Suite 'ReducerTests' passed …  Executed 7 tests, with 0 failures
Test Suite 'StoreTests'   passed …  Executed 8 tests, with 0 failures
Executed 15 tests, with 0 failures (0 unexpected)
```

两个测试套件共 15 个测试：`ReducerTests` 7 个，`StoreTests` 8 个，全部通过。

## ⚓ 回到示例
| 步骤 | 对应测试 |
|---|---|
| 2 订阅 | `testSubscriberGetsCurrentStateThenEveryChange` |
| 3–4 加载（成功 / 失败） | `testLoadItemsSuccess`、`testLoadItemsFailure`、`testLoadLifecycle` |
| 5 添加 | `testAddItemAppendsTrimmedName`、`testAddBlankItemIsIgnored` |
| 6 勾选 | `testToggleFlipsOnlyTheMatchingItem` |
| 7 过滤 / selector | `testFilterAndSelectors` |
| 8 清除 / 删除（不可变性） | `testReducerDoesNotMutateItsInput` |
| 9 日志 | `testLoggingMiddlewareLogsActionAndResult` |
| Middleware 链 | `testMiddlewareRunsInOrderAroundTheReducer`、`testMiddlewareCanSwallowAnAction` |
| `combineReducers` | `testCombineReducersAndPullbackMatchHandWrittenRoot` |
| `select` / `binding` 辅助方法 | `testSelectSubscriptionSkipsRepeats`、`testBindingDispatchesInsteadOfMutating` |

## 出错时的表现
| 错误 | 结果 |
|---|---|
| 在测试里用 `Task.sleep`「等网络返回」 | 又慢又不稳定；应改用 expectation 等待某个状态 |
| 使用真实的网络 service | 离线时测试失败；务必注入桩实现 |
| 异步测试里没有取消订阅 | 闭包可能活得比测试还久，导致同一个 expectation 被 fulfill 两次 |
| 测视图而不是测 reducer | 测试慢，而且布局一改就挂 |

---
← [05.7 · 接入 SwiftUI](07-connecting-swiftui.md) · 下一篇 → [06 · 完整演练](../06-walkthrough.md) · [概念地图](../03-concept-map.md)
