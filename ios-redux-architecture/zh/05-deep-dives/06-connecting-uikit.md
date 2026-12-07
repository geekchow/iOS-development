# 05.6 · 接入 UIKit：视图控制器如何订阅、渲染和派发

> 英文原文：[5.6 — Connecting UIKit](../../05-deep-dives/06-connecting-uikit.md)
>
> **你在哪里：**8 篇深入专题中的第 6 篇。**对应示例步骤：**2、5、6、7。
> **读完本篇你会知道：**一个 VC（View Controller，视图控制器）如何拿到 store、订阅它、渲染状态、把手势变成 action，以及如何避免循环引用和多余的刷新。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| VC | View Controller | 视图控制器 |
| UI | User Interface | 用户界面 |
| ID | Identifier | 标识符 |

## 为什么需要它
UIKit 是命令式的：要改变界面，就得调用视图上的方法。Redux 是声明式的：「这是完整的状态，照着显示就行。」连接两者的桥梁是一个只做两件事的 VC：

1. **状态 → UI（User Interface，用户界面）：**一个唯一的 `render(_ state:)` 方法。
2. **UI → Action：**手势处理函数，内部只调用 `store.dispatch`。

VC 自己不持有任何应用数据。

## 基本模式

*VC 在两个方向上各做什么？*

```mermaid
flowchart LR
  S[("Store")] -- "subscribe：<br/>render(state)" --> VC["ShopListViewController"]
  VC -- "配置" --> UI["表格、加载指示器、<br/>分段控件"]
  UI -- "点击、滑动、添加" --> VC
  VC -- "store.dispatch(action)" --> S
```

## 在 ShopList 中逐步实现

### 1. 注入 store

```swift
final class ShopListViewController: UITableViewController {
    private let store: Store<AppState, AppAction>
    private var subscription: Subscription?
    private var items: [ShopItem] = []        // a render cache, NOT a source of truth

    init(store: Store<AppState, AppAction>) {
        self.store = store
        super.init(style: .insetGrouped)
    }
```

这里的 `items` 只是表格当前显示的内容，好让 `numberOfRowsInSection` 和 `cellForRowAt` 有东西可读。它总是被状态覆盖，VC 从不直接修改它。

### 2. 在 `viewDidLoad` 中订阅

```swift
    override func viewDidLoad() {
        super.viewDidLoad()
        // … build views, add actions …

        subscription = store.subscribe { [weak self] state in
            self?.render(state)
        }
    }
```

- `[weak self]`：store 的生命周期比 VC 长，强引用捕获会让 VC 永远无法释放（关于 `[weak self]`，详见[启动系列 05.6](../../../ios-app-startup/zh/05-deep-dives/06-onboarding-button-closure.md)）。
- 订阅令牌保存在 `subscription` 里。VC 被释放时，令牌随之释放，store 也就丢掉了这个闭包。
- `subscribe` 会立即调用一次 `render`，所以第一帧就是正确的。

### 3. 渲染完整状态

```swift
    private func render(_ state: AppState) {
        filterControl.selectedSegmentIndex = Filter.allCases.firstIndex(of: state.filter) ?? 0
        state.list.isLoading ? spinner.startAnimating() : spinner.stopAnimating()

        if let message = state.list.errorMessage {
            tableView.backgroundView = label(message)
        } else if state.visibleItems.isEmpty && !state.list.isLoading {
            tableView.backgroundView = label("Nothing here")
        } else {
            tableView.backgroundView = nil
        }

        guard state.visibleItems != items else { return } // skip work when nothing visible changed
        items = state.visibleItems
        tableView.reloadData()
    }
```

`render` 是**幂等**的：用同一个状态调用两次，屏幕完全一样。它不去问「哪里变了？」，而是把所有东西都设置一遍。廉价的属性（分段索引、加载指示器）直接重新赋值；唯一昂贵的操作 `reloadData()`，则由一次对表格显示内容的 `Equatable` 比较来把关。

如果想要带动画的行变化，可以把 `reloadData()` 换成 `UITableViewDiffableDataSource`，用 `state.visibleItems` 构建快照（snapshot）后应用。diffable 数据源会替你算出插入和删除，这正契合 Redux「把整份数据给我」的风格。

### 4. 从手势派发 action

```swift
    // Row tap
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        store.dispatch(.toggleItem(id: items[indexPath.row].id))
    }

    // Segmented control
    filterControl.addAction(UIAction { [weak self] _ in
        guard let self else { return }
        self.store.dispatch(.setFilter(Filter.allCases[self.filterControl.selectedSegmentIndex]))
    }, for: .valueChanged)

    // "+" → alert → Add
    alert.addAction(UIAlertAction(title: "Add", style: .default) { [weak self, weak alert] _ in
        self?.store.dispatch(.add(alert?.textFields?.first?.text ?? ""))
    })

    // Swipe to delete
    let delete = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
        self?.store.dispatch(.deleteItem(id: id))
        done(true)
    }
```

这些处理函数没有一个会亲自修改 UI，连勾选标记也不例外：它之所以出现，是因为 reducer 改变了状态，然后 store 调用了 `render`。

## 在多个页面间共享 store

```swift
// SceneDelegate
let list = UINavigationController(rootViewController: ShopListViewController(store: store))
let summary = UIHostingController(rootView: SummaryView().environmentObject(store))
```

每个需要数据的 VC 都通过初始化方法拿到**同一个**实例。之后推入的详情页会以 `ItemDetailViewController(store: store, itemID: id)` 的形式创建，并自行订阅。

## 只订阅状态的一部分
每个 action 都会调用每一个订阅者。对于只关心状态某一部分的页面，ReduxKit 提供了一个 `select` 重载：它记住上一次的值，只在值变化时才回调你：

```swift
// ReduxKit/Store+Select.swift
extension Store {
    public func subscribe<Value: Equatable>(
        select: @escaping (State) -> Value,
        _ onChange: @escaping (Value) -> Void
    ) -> Subscription {
        var last: Value?
        return subscribe { state in
            let value = select(state)
            guard value != last else { return }
            last = value
            onChange(value)
        }
    }
}

// Usage: only called when the filter actually changes
filterSubscription = store.subscribe(select: \.filter) { [weak self] filter in
    self?.updateFilterBadge(filter)
}
```

ReSwift 也有同样的功能：`store.subscribe(self) { $0.select(\.filter).skipRepeats() }`。

## ⚓ 回到示例
- **步骤 2。**`viewDidLoad` → `subscribe` → `render(emptyState)`：分段控件选中「All」，没有加载指示器，显示「Nothing here」。
- **步骤 5。**弹窗里点 *Add* → `dispatch(.add("Apples"))` → 以 4 个商品调用 `render` → `items != visibleItems` → `reloadData()`。
- **步骤 6。**点击某一行 → `dispatch(.toggleItem(id:))` → `render` → Milk 出现勾选标记。
- **步骤 7。**点击分段控件 → `dispatch(.setFilter(.toBuy))` → `render` → `visibleItems` 变短 → 刷新表格。

## 出错时的表现
| 错误 | 结果 |
|---|---|
| 在点击处理函数里 `tableView.reloadRows` / `cell.accessoryType = .checkmark` | 一旦 action 被吞掉或被改写，UI 和状态就不一致了 |
| 在 VC 里修改 `items` | 下一次 render 就会把它覆盖，修改看起来凭空消失 |
| 在 `subscribe` 中强引用 `self` | VC 泄漏：被 pop 之后仍在不停渲染 |
| 在 `viewWillAppear` 里订阅却不取消 | 每次出现都多一个订阅：`render` 会执行 N 次 |
| 过滤条件变化后仍按行号取数据 | 切换了错误的商品；应当派发 ID（Identifier，标识符） |

---
← [05.5 · Middleware：副作用与异步](05-middleware.md) · 下一篇 → [05.7 · 接入 SwiftUI](07-connecting-swiftui.md) · [概念地图](../03-concept-map.md)
