# 05.6 · 闭包实战：「Get started」按钮

> 英文原文：[5.6 — Closures in Practice: The "Get started" Button](../../05-deep-dives/06-onboarding-button-closure.md)
>
> **你在哪里：**第六篇，也是最后一篇深入专题。放大[贯穿示例](../04-running-example.md)第 7 步（替换根视图控制器）背后的那四行代码，闭包、窗口和视图控制器生命周期在这里交汇。
> **读完本篇你会知道：**新手引导按钮的闭包里每个符号具体做了什么，为什么要弱引用 `self`，为什么在点击时才去取窗口，以及换一种写法会坏在哪里。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| iOS | iPhone Operating System | iPhone 操作系统 |
| VC | View Controller | 视图控制器 |
| UI | User Interface | 用户界面 |
| UIKit | User Interface Kit | Apple 的 UI 框架 |

代码来自 `sample/LaunchLab/Controllers/OnboardingViewController.swift:38-41`：

```swift
let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
    guard let window = self?.view.window else { return }
    RootRouter.finishOnboarding(in: window)
})
```

只有四行，却涉及五个 Swift/UIKit 概念：尾随闭包、逃逸闭包、捕获列表、可选链，以及延迟求值。（前两个概念的完整讲解见侧栏 [05.6a · 尾随闭包与逃逸闭包](06a-trailing-and-escaping-closures.md)。）

---

## 1. 这是个什么东西

### 1.1 UIAction { ... } 是一个尾随闭包

`UIAction` 有这样一个初始化方法（iOS 14+）：

```swift
convenience init(title: String = "",
                 image: UIImage? = nil,
                 identifier: UIAction.Identifier? = nil,
                 discoverabilityTitle: String? = nil,
                 attributes: UIMenuElement.Attributes = [],
                 state: UIMenuElement.State = .off,
                 handler: @escaping UIActionHandler)
```

除了 `handler`，其他参数都有默认值，而 `handler` 正好是最后一个参数。Swift 允许把最后一个闭包参数挪到括号外面，括号空了还可以整个省掉。所以下面两种写法完全等价：

```swift
UIAction(handler: { [weak self] _ in ... })
UIAction { [weak self] _ in ... }
```

### 1.2 闭包的类型

```swift
typealias UIActionHandler = (UIAction) -> Void
```

闭包会收到触发它的那个 `UIAction`（一个处理函数服务多个 action 时，或者你想拿 `action.sender` 时有用）。这段代码用不到它，所以参数名写成 `_`，意思是「接收这个参数，然后丢掉」。

### 1.3 它是 @escaping 的

闭包不会立刻执行。`UIAction` 把它**存**起来，按钮再把 action **存**起来，等用户点击时 UIKit 才调用这个闭包。一个比「把它传进去的那次函数调用」活得更久的闭包，叫作*逃逸*闭包；循环引用正是从逃逸闭包里来的（见第 3 节）。

---

## 2. 每一行在什么时候运行

这是最需要理解的一点：**闭包体是在点击时运行的，不是在 `viewDidLoad` 运行时。**

```mermaid
sequenceDiagram
    participant VC as OnboardingViewController
    participant Btn as UIButton
    participant User as 用户
    participant RR as RootRouter
    participant Win as UIWindow

    Note over VC: viewDidLoad()
    VC->>Btn: init(configuration:,<br/>primaryAction: UIAction{闭包})
    Note over Btn: 闭包被存起来，<br/>并未执行
    Note over VC: 视图稍后才加入窗口<br/>（viewWillAppear /<br/>viewDidAppear）
    User->>Btn: 点击「Get started」
    Btn->>Btn: 运行闭包
    Btn->>VC: self?.view.window<br/>（读取弱引用）
    VC-->>Btn: UIWindow
    Btn->>RR: finishOnboarding(in: window)
    RR->>RR: hasCompletedOnboarding<br/>= true
    RR->>Win: rootViewController =<br/>UITabBarController
    Note over VC: 旧的根视图控制器<br/>被释放，deinit
```

正因为这个时序，代码才在闭包**里面**读取 `view.window`。在 `viewDidLoad` 里，视图已经创建，但还没有加到任何窗口上，所以那时 `view.window` 是 `nil`。提前取窗口的写法是错的：

```swift
// BROKEN: view.window is nil during viewDidLoad
let window = view.window
let button = UIButton(configuration: config, primaryAction: UIAction { _ in
    guard let window else { return }       // always returns
    RootRouter.finishOnboarding(in: window)
})
```

在点击时惰性地读取窗口，拿到的就是视图*此刻*真正所在的那个窗口。这也意味着视图控制器永远不需要被告知自己属于哪个窗口。这一点在 iPad 上很重要：那里可能有好几个场景（也就有好几个窗口），每个都可能正在显示新手引导。

---

## 3. [weak self]：捕获列表

### 3.1 捕获列表做什么

一个引用了 `self` 的闭包会持有 `self` 的引用，保证闭包稍后运行时 `self` 还在。默认情况下这个引用是**强**引用。捕获列表 `[weak self]` 的意思是：「在这个闭包里，`self` 是一个**弱**引用」，也就是说：

- 它不会让视图控制器一直活着；
- 视图控制器被释放后，它会自动变成 `nil`。

因为可能变成 `nil`，闭包里 `self` 的类型是 `OnboardingViewController?`（一个 Optional），而不是 `OnboardingViewController`。

### 3.2 它防住了哪个循环

沿着所有权箭头看（实线 = 强引用）：

```mermaid
flowchart LR
    W[UIWindow] -->|rootViewController| VC[OnboardingViewController]
    VC -->|view| V[UIView]
    V -->|subviews| S[UIStackView]
    S -->|arrangedSubviews| B[UIButton]
    B -->|primaryAction| A[UIAction]
    A -->|handler| C[闭包]
    C -.->|"weak self"| VC
```

如果是强捕获，那条虚线就变成实线，形成一个环：**VC → view → stack → button → action → 闭包 → VC**。环里没有任何一个对象的引用计数能降到零。

而这里的环不只是理论上的，因为闭包*做的事*恰好会触发它。`finishOnboarding` 替换了 `window.rootViewController`，窗口放开了对新手引导视图控制器的引用，这正是该视图控制器应该被释放的时刻。如果是强捕获，这个环会让它继续活着：新手引导页面、它的视图层级和按钮会在应用余下的整个生命周期里一直留在内存中，`deinit` 永远不会执行。这正是 [05.5 · 视图控制器的生命周期](05-view-controller-lifecycle.md)里「出错时的表现」表格列出的那种泄漏。

用了 `[weak self]`，窗口一放手，视图控制器的引用计数就降为零，它被释放，并把视图、按钮、action 和闭包一起带走。

### 3.3 为什么不用 [unowned self]？

`unowned` 同样能避免循环，但它假定闭包运行时 `self` 一定还活着，否则就会**崩溃**。在眼下这个布局里，按钮实际上不可能比视图控制器活得更久，所以 `unowned` 大概也能用。`weak` 的代价只是一次 Optional 检查，却能扛住重构（比如以后有人把这个 action 交给一个活得更久的对象）。通常的规则是：默认用 `weak`，只有在能证明生命周期关系时才用 `unowned`。

---

## 4. guard let window = self?.view.window else { return }

从右往左读：

| 片段 | 类型 | 含义 |
|---|---|---|
| `self` | `OnboardingViewController?` | 弱引用，可能是 `nil` |
| `self?.view` | `UIView?` | 可选链：如果 `self` 是 `nil`，整条链就此停下并得到 `nil` |
| `.view.window` | `UIWindow?` | `UIView.window` 本身就是 Optional（视图不在窗口里时为 `nil`） |
| `guard let window = ...` | `UIWindow` | 解包；从这一行往下，`window` 不再是 Optional |
| `else { return }` | — | 任何一步是 `nil` 就安静地退出 |

可选链会把结果*压平*：虽然 `self` 和 `window` 都是 Optional，结果仍然是一个 `UIWindow?`，而不是 `UIWindow??`。

这个 `guard` 覆盖了两种「实际上不会发生，但以防万一」的情况：

1. **视图控制器已经不在了。** `self` 是 `nil`。
2. **视图不在屏幕上。** `view.window` 是 `nil`，比如视图被移除之后，转场过程中又来了一次点击。

两种情况下，什么都不做就是正确的行为。

### 等价的现代写法（Swift 5.7+）

```swift
UIAction { [weak self] _ in
    guard let self, let window = view.window else { return }
    RootRouter.finishOnboarding(in: window)
}
```

`guard let self` 会把弱引用升级为强引用，**但只在这一次调用期间有效**。之后 `self` 不再是 Optional，可以直接写 `view.window`，不必写 `self?.`。这并不会把循环带回来：这个强引用只是一个局部变量，闭包返回时就消失了，而被存起来的闭包仍然是弱捕获 `self`。

---

## 5. RootRouter.finishOnboarding(in: window)

```swift
static func finishOnboarding(in window: UIWindow) {
    hasCompletedOnboarding = true                 // persisted in UserDefaults
    setRoot(makeMainInterface(), in: window)      // cross-dissolve to the tab bar
}
```

闭包本身不做任何导航决策，它只是把窗口交给 `RootRouter`，由后者决定「哪个页面当根」（见 [05.4 · UIWindow 与根视图控制器](04-window-and-root-view-controller.md)）。这样新手引导页就不需要知道它之后是什么。`DeepLinkHandler`（`sample/LaunchLab/Infrastructure/DeepLinkHandler.swift:19`）也复用了同一个函数，这就是把窗口作为参数传进去、而不是写死的好处。

**线程：**UIKit 在主线程上调用 action 处理函数，而 `RootRouter` 标注了 `@MainActor`，所以这次调用不需要 `await`，也不需要切换线程。

---

## 6. 另一种写法：target-action

iOS 14 之前，你会这么写：

```swift
button.addTarget(self, action: #selector(getStarted), for: .primaryActionTriggered)

@objc private func getStarted() {
    guard let window = view.window else { return }
    RootRouter.finishOnboarding(in: window)
}
```

`UIControl` 对 target 是**弱**持有的，所以 target-action 永远不会产生这种循环，也不需要捕获列表。`UIAction` 闭包写法胜在局部性：行为就写在触发它的按钮旁边，不用在别处另写一个 `@objc` 方法。代价是*你*得记得写 `[weak self]`。

| | `UIAction` 闭包 | Target-action |
|---|---|---|
| 代码写在哪里 | 内联，就在按钮旁边 | 单独的 `@objc` 方法 |
| 循环引用风险 | 有，需要 `[weak self]` | 没有，target 是弱持有的 |
| 需要 `@objc` / selector | 不需要 | 需要 |
| 最低 iOS 版本 | 14 | 2 |

---

## 结论

- `UIAction { [weak self] _ in ... }` 是一个类型为 `(UIAction) -> Void` 的**尾随逃逸闭包**。被忽略的 `_` 就是这个 action 本身。
- 闭包体在**点击时**运行。所以要在闭包里读取 `view.window`：在 `viewDidLoad` 里窗口还是 `nil`。
- `[weak self]` 打断了 **VC → view → button → action → 闭包 → VC** 这个环。没有它，新手引导视图控制器会在 `finishOnboarding` 把它换下根位置之后立刻泄漏。
- `guard let window = self?.view.window` 用「什么都不做」安全地处理了「视图控制器已不在」和「视图不在窗口里」两种情况。
- 导航交给 `RootRouter` 负责，闭包只是一座从 UI 事件通往应用级决策的薄桥。

---
← [05.5 · 视图控制器的生命周期](05-view-controller-lifecycle.md) · 下一篇 → [06 · 完整演练](../06-walkthrough.md) · [概念地图](../03-concept-map.md)
