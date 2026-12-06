# 05.2 · Action：所有可能发生的事

> 英文原文：[5.2 — Actions: Everything That Can Happen](../../05-deep-dives/02-actions.md)
>
> **你在哪里：**8 篇深入专题中的第 2 篇。**对应示例步骤：**5、6、7。
> **读完本篇你会知道：**为什么 action 用 `enum` 表示，怎么给它命名，异步工作如何拆成多个 action，以及为什么 ID 和时间戳要在派发*之前*生成。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| ID | Identifier | 标识符 |
| UUID | Universally Unique Identifier | 通用唯一标识符 |
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |

## 为什么需要它
问题 P2 是*修改来自四面八方*。如果每一次修改都必须先写成一个值，那么所有修改都会经过同一扇门（`dispatch`），每一次都可以被记录、检查和测试。

## 它是什么
action 是一个**描述「发生了什么」的普通值**。在 JavaScript 的 Redux 里，它是 `{ type: "ADD_ITEM", name: "Milk" }` 这样的对象。在 Swift 里，带关联值的 `enum` 能做同样的事，而且编译器会帮你检查每一个 case：

```swift
// ShopListCore/Actions.swift
public enum AppAction: Equatable {
    // User intents
    case addItem(id: UUID, name: String)
    case toggleItem(id: UUID)
    case deleteItem(id: UUID)
    case clearBought
    case setFilter(Filter)

    // Async lifecycle of "load the saved list"
    case loadItems
    case loadSucceeded([ShopItem])
    case loadFailed(String)
}
```

因为它是 `enum`，漏掉某个 case 的 reducer 根本编译不过（除非用了 `default:`，所以 ShopList 的 reducer 会把每个 case 都列出来）。

## 枚举还是协议
[ReSwift](https://github.com/ReSwift/ReSwift) 和很多手写的 store 把 action 定义成遵循某个标记协议的类型（`protocol Action {}`、`struct AddItem: Action`）。两种做法都可行：

| | `enum AppAction` | `protocol Action` + 结构体 |
|---|---|---|
| 穷尽式 `switch` | ✅ 编译器检查 | ❌ 需要 `as?` 转换和 `default` |
| 从另一个模块添加 action | ❌ 必须修改这个枚举 | ✅ 加一个结构体就行 |
| 测试用的 `Equatable` | ✅ 自动合成 | 每个结构体各自实现 |
| 最适合 | 单一应用模块 | 有多个功能模块的大型应用 |

模块化应用的折中做法：每个功能一个枚举（`ListAction`、`AuthAction`），再由根枚举包起来（`case list(ListAction)`）。

## 命名：描述事件，而不是 setter
优先用说明**发生了什么**的名字，而不是说明**要设置什么**的名字：

| 推荐 | 避免 | 原因 |
|---|---|---|
| `toggleItem(id:)` | `setItems([ShopItem])` | 由 reducer 而不是视图来决定新的商品列表 |
| `loadSucceeded(items)` | `setLoading(false)` + `setItems(items)` | 一个事件 = 一个 action；中间不会出现只改了一半的状态 |
| `clearBought` | 调用 N 次 `deleteItem` | 一行日志、一次状态变化、一次重新渲染 |

## 异步 = 多个 action
一次网络请求不可能是一个 action，因为 reducer 是同步的纯函数。它会变成一组 action 构成的**生命周期**：

*一次异步操作如何对应到多个 action？*

```mermaid
stateDiagram-v2
  state "空闲" as Idle
  state "加载中" as Loading
  state "已加载" as Loaded
  state "失败" as Failed
  [*] --> Idle
  Idle --> Loading: loadItems
  Loading --> Loaded: loadSucceeded(items)
  Loading --> Failed: loadFailed(message)
  Failed --> Loading: loadItems
  Loaded --> Loading: loadItems
```

`loadItems` 由 UI 派发。另外两个由 `apiMiddleware` 在 `Task` 结束时派发（[5.5](05-middleware.md)）。

## Action creator：不纯的部分放这里
reducer 必须是纯的，所以不能调用 `UUID()` 或 `Date()`。ShopList 在派发**之前**，在一个 *action creator* 里生成新商品的 ID：

```swift
extension AppAction {
    public static func add(_ name: String) -> AppAction {
        .addItem(id: UUID(), name: name)
    }
}

// In the view controller
store.dispatch(.add("Apples"))
```

这样 ID 由 action 带着，reducer 就是确定性的；测试可以派发 `.addItem(id: knownID, name: "Milk")`，并断言确切的结果。

## ⚓ 回到示例
- **第 5 步。** `.add("Apples")` → `.addItem(id: 9F3C…, name: "Apples")`。日志里显示的是完整的 action，连 ID 都在。
- **第 6 步。** 点击一行会派发 `.toggleItem(id: milk.id)`。视图控制器传的是 **ID**，而不是行号；筛选条件一变行号就会变，ID 却不会。
- **第 7 步。** `.setFilter(.toBuy)` 把选中的筛选条件作为数据带在身上。

## 出错时的表现
| 错误 | 结果 |
|---|---|
| 在 reducer 里调用 `UUID()` / `Date()` | 测试无法预测输出；重放日志会得到不同的结果 |
| 传行号而不是 ID | 筛选或排序之后，勾选的是错误的商品 |
| 到处都是 `setX` 式的 action | 逻辑泄漏到视图里；Redux 变成了一个多绕几步的全局变量 |
| 每个 reducer 的 switch 都写 `default:` | 新加的 action 悄无声息地什么都不做；编译器也没法提醒你 |

---
← [05.1 · State：整个应用只有一个值](01-state.md) · 下一篇 → [05.3 · Reducer：纯函数的状态转换](03-reducers.md) · [概念地图](../03-concept-map.md)
