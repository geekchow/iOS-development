# 05.7 · 接入 SwiftUI：同一个 store 如何驱动 SwiftUI 视图

> 英文原文：[5.7 — Connecting SwiftUI](../../05-deep-dives/07-connecting-swiftui.md)
>
> **你在哪里：**8 篇深入专题中的第 7 篇。**对应示例步骤：**2、8。
> **读完本篇你会知道：**同一个 `Store` 如何通过 `ObservableObject` 驱动 SwiftUI，如何构造「写入即派发」的绑定，以及 iOS 17 起的 `@Observable` 宏会带来哪些变化。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| TCA | The Composable Architecture | 可组合架构（Point-Free 出品的 Swift 框架） |

## 为什么需要它
SwiftUI 本身就是按 Redux 的方式工作的：`body` 是状态的函数，你从来不会调用「更新这个 label」。所以这里的桥梁比 UIKit 还要薄。store 只需要告诉 SwiftUI 什么时候该重新调用 `body`。

## 桥梁只有一行
`Store` 遵循 `ObservableObject`，而 `reduce` 会在写入新状态之前调用 `objectWillChange.send()`（[05.4](04-store.md) 中的 ⑦）。SwiftUI 需要的就只有这些。

```swift
// SceneDelegate (UIKit app hosting a SwiftUI tab)
let summary = UIHostingController(rootView: SummaryView().environmentObject(store))

// In a pure SwiftUI app it would be:
@main struct ShopListApp: App {
    @StateObject private var store = makeShopListStore(service: FakeShopListService())
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(store) }
    }
}
```

## 视图

```swift
struct SummaryView: View {
    @EnvironmentObject private var store: Store<AppState, AppAction>

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ProgressView(value: store.state.progress) {
                        Text("\(store.state.remainingCount) of \(store.state.list.items.count) left to buy")
                    }
                }
                Section("Bought") {
                    ForEach(store.state.list.items.filter(\.isBought)) { item in
                        Button(item.name) { store.dispatch(.toggleItem(id: item.id)) }
                    }
                }
                Section {
                    Button("Clear bought items", role: .destructive) { store.dispatch(.clearBought) }
                        .disabled(store.state.remainingCount == store.state.list.items.count)
                    Button("Reload from server") { store.dispatch(.loadItems) }
                        .disabled(store.state.list.isLoading)
                }
            }
            .navigationTitle("Summary")
        }
    }
}
```

和 UIKit 一样，也是两个方向：
- **读：**在 `body` 里读取 `store.state.…` 和 selector（`progress`、`remainingCount`）。
- **写：**在按钮动作里调用 `store.dispatch(…)`。商品列表没有任何 `@State` 副本。

## 写入即派发的绑定
`Toggle`、`Picker`、`TextField` 这类 SwiftUI 控件需要一个 `Binding`。直接绑定到状态的双向绑定会破坏「状态只读」这条原则。正确做法是构造一个绑定：`get` 读取状态，`set` 派发 action。ReduxKit 自带这个辅助方法（由 `testBindingDispatchesInsteadOfMutating` 测试覆盖）：

```swift
// ReduxKit/Store+Select.swift
extension Store {
    func binding<Value>(
        _ get: @escaping (State) -> Value,
        send action: @escaping (Value) -> Action
    ) -> Binding<Value> {
        Binding(get: { get(self.state) }, set: { self.dispatch(action($0)) })
    }
}

// Usage
Picker("Filter", selection: store.binding(\.filter, send: AppAction.setFilter)) {
    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) }
}
.pickerStyle(.segmented)
```

这个 Picker *看起来*仍是双向绑定，但每一次变化都会依次经过 `dispatch`、middleware 和 reducer。TCA（The Composable Architecture，可组合架构）里的 `store.binding(get:send:)` / `@BindingState` 只是同一思路的更精致版本。

## 视图的局部状态完全可以留在本地
文本框里正在输入的文字没必要放进 store：

```swift
struct AddItemField: View {
    @EnvironmentObject private var store: Store<AppState, AppAction>
    @State private var draft = ""                 // local, throw-away

    var body: some View {
        TextField("New item", text: $draft)
            .onSubmit {
                store.dispatch(.add(draft))       // only the *result* goes to the store
                draft = ""
            }
    }
}
```

## 性能：谁会重新渲染？
使用 `ObservableObject` 时，**每一个**观察 store 的视图都会在**每一个** action 之后重新计算 `body`，哪怕这个 action 改的是它根本不显示的东西。SwiftUI 随后会对结果做 diff，所以屏幕只在需要的地方变化，但 `body` 的计算开销照样存在。小应用无所谓；大应用可以这样处理：

| 技巧 | 做法 |
|---|---|
| 向下传值，而不是传 store | 父视图读取 `store.state.x`，子视图接收 `let x: X`（如果子视图遵循 `Equatable`，只有 `x` 变化时子视图的 `body` 才会重算） |
| 按页面划分的 view store | 每个页面一个小的 `ObservableObject`：订阅主 store、选出自己的那一片，只在这一片变化时才发布 |
| `@Observable`（iOS 17+） | 字段级追踪，见下文 |

### 使用 `@Observable`（iOS 17+）
Observation 框架会追踪 **`body` 实际读取了哪些属性**。如果 `Store` 改用 `@Observable` 而不是 `ObservableObject`，一个只读取 `store.state.filter` 的视图*依然*会在每个 action 后重新渲染，因为 `state` 是一个属性，每次都被整体替换。要真正受益，要么把 store 的状态拆成多个独立的可观察属性，要么像上面那样使用按页面划分的 view store。这也正是 TCA 推出自己的 `@ObservableState` 宏的主要原因：在单一的状态值上实现逐字段追踪。

## ⚓ 回到示例
- **步骤 2。**`SummaryView` 从环境中拿到 store；`body` 读到 `progress = 0`、「0 of 0 left to buy」，「Reload」按钮可用。
- **步骤 3–4。**`.loadItems` → `objectWillChange` → `body` 重算，「Reload」被禁用；`.loadSucceeded` 之后显示「2 of 3 left to buy」。
- **步骤 6。**在 **UIKit** 标签页上的一次点击会更新这个 SwiftUI 视图，因为两者读取的是同一个 `store.state`。
- **步骤 8。**点击 *Clear bought items* → `dispatch(.clearBought)` → SwiftUI 视图通过 `objectWillChange` 重新渲染，UIKit 列表则通过它的订阅重新渲染。

## 出错时的表现
| 错误 | 结果 |
|---|---|
| `@State var items = store.state.list.items` | 只拷贝了一次的副本，永远不会更新（又是问题 P1） |
| 绑定 `$store.state.filter` | 编译不通过（`private(set)`），而这恰恰是设计意图；请改用写入即派发的绑定 |
| 在视图内部写 `@ObservedObject var store = makeStore()` | 视图每次重建都会生成新的 store，状态随机被重置。应只创建一次（在根部用 `@StateObject`）再注入 |
| 忘了 `.environmentObject(store)` | 运行时崩溃：*No ObservableObject of type Store found* |

---
← [05.6 · 接入 UIKit](06-connecting-uikit.md) · 下一篇 → [5.8 · 测试（英文）](../../05-deep-dives/08-testing.md) · [概念地图](../03-concept-map.md)
