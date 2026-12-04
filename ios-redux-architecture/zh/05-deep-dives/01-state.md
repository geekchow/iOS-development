# 05.1 · State：整个应用只有一个值

> 英文原文：[5.1 — State: One Value for the Whole App](../../05-deep-dives/01-state.md)
>
> **你在哪里：**8 篇深入专题中的第 1 篇。**对应示例步骤：**1、7。
> **读完本篇你会知道：**如何用 Swift 值来建模应用状态，如何把它拆成切片（slice），什么该放进状态、什么不该放，以及为什么派生数据不放进状态。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| UUID | Universally Unique Identifier | 通用唯一标识符 |

## 为什么需要它
[第 1 篇](../01-why.md)里的问题 P1 是*状态重复*：两个页面各有一份 `items`。解决办法是让应用知道的一切只有**一份**描述，所有页面都从它读取。

## 它是什么
状态是一个**普通值**：由 `struct`、`enum`、数组和 Optional 组成的一棵树。它没有行为，也不引用任何其他东西。

```swift
// ShopListCore/State.swift
public struct ShopItem: Equatable, Identifiable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var isBought: Bool
}

public enum Filter: String, CaseIterable, Equatable, Sendable {
    case all = "All", toBuy = "To buy", bought = "Bought"
}

public struct ListState: Equatable {
    public var items: [ShopItem] = []
    public var isLoading = false
    public var errorMessage: String?
}

public struct AppState: Equatable {
    public var list = ListState()
    public var filter: Filter = .all
}
```

*状态树长什么样？*

```mermaid
flowchart TB
  A["AppState"] --> L["list: ListState"]
  A --> F["filter: Filter"]
  L --> I["items: [ShopItem]"]
  L --> LD["isLoading: Bool"]
  L --> E["errorMessage: String?"]
  I --> SI["ShopItem<br/>id、name、isBought"]
```

## 设计规则

### 使用值类型
`struct` 和 `enum` 具有**值语义**：赋值或传参都会得到一份独立的副本。这免费带来了 Redux 的两条保证：

- reducer 没法偷偷修改*旧*状态，因为它手里只有一份副本。
- 一个订阅者手里拿着的旧状态，不会在它不知情时被改掉。

Swift 的数组是惰性复制的（写时复制，copy-on-write），所以每个 action 都「复制」一次 `AppState` 的开销很小，直到真正有东西被修改为止。

### 让它遵循 Equatable
有了 `Equatable`，订阅者在自己关心的部分没变时就可以跳过工作（[5.6，英文](../../05-deep-dives/06-connecting-uikit.md)里的 `guard state.visibleItems != items`），测试也能写成一行：`XCTAssertEqual(state, expected)`。

### 拆成切片
`AppState` 有一个 `list` 切片和一个 `filter` 切片，每个切片有自己的 reducer（[5.3，英文](../../05-deep-dives/03-reducers.md)）。应用更大时，你会再加上 `auth`、`settings`、`cart` 等切片，每个都由一个 reducer 负责。

### 显式建模状态标志
`isLoading` 和 `errorMessage` 是状态的一部分，而不是某个视图控制器私下记录的东西。正因如此，第 3 步里两个标签页才能在互不通信的情况下同时显示加载状态。对于更复杂的页面，用枚举表达会更清楚：

```swift
enum Loadable<Value> { case idle, loading, loaded(Value), failed(String) }
```

### 不存派生数据
`remainingCount` 和 `visibleItems` **不**存进状态，而是由 selector 计算出来：

```swift
// ShopListCore/Selectors.swift
extension AppState {
    public var visibleItems: [ShopItem] {
        switch filter {
        case .all:    return list.items
        case .toBuy:  return list.items.filter { !$0.isBought }
        case .bought: return list.items.filter { $0.isBought }
        }
    }
    public var remainingCount: Int { list.items.filter { !$0.isBought }.count }
}
```

如果把 `remainingCount` 存起来，每一个改动商品的 reducer 分支都得记得更新它（问题 P6）。计算出来的值不会失真。

## 什么该放进状态，什么不该

| 放进状态 | 不放进状态 |
|---|---|
| 来自服务器或磁盘的数据（`items`） | `UIView`、`UIViewController`、`UIImage` |
| 其他页面也关心的用户选择（`filter`） | 服务、`URLSession`、闭包 |
| 加载和错误状态 | 派生值（用 selector） |
| 导航状态，*前提是*有好几个地方需要驱动它 | 纯粹的局部 UI 状态：正在输入的文字、滚动偏移量、动画进度 |

**经验法则：**如果有两个地方需要它，或者你希望在 bug 报告里看到它，它就属于 store。如果只有一个视图关心它，而且丢了也无伤大雅，就把它留在视图里。

## ⚓ 回到示例
- **第 1 步。** store 的初始值是 `AppState()`：`list.items = []`，`isLoading = false`，`filter = .all`。
- **第 7 步。** 点击 *To buy* 只改变了 `filter`，`items` 没有被动过；表格显示的行变少，是因为视图控制器渲染的是 `visibleItems` 这个 **selector**。

## 出错时的表现
| 错误 | 结果 |
|---|---|
| 状态是 `class` | reducer 修改了旧实例；「之前」和「之后」是同一个对象，变化检测和日志都会失效 |
| 把 `remainingCount` 存起来 | 一旦某个 reducer 分支忘了更新它，计数就开始失真 |
| 两个数据源（状态里一份，*再加上*视图控制器的属性一份） | 最初的 P1 bug 又回来了 |
| 把 `UIImage` 或闭包放进状态 | 无法 `Equatable`，无法测试，也没法记录或保存 |

---
← [04 · 贯穿示例：ShopList 购物清单](../04-running-example.md) · 下一篇 → [5.2 · Action：所有可能发生的事（英文）](../../05-deep-dives/02-actions.md) · [概念地图](../03-concept-map.md)
