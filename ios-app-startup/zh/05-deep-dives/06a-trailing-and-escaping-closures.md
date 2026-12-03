# 05.6a · 侧栏：尾随闭包与逃逸闭包

> 英文原文：[5.6a — Sidebar: Trailing Closures vs. Escaping Closures](../../05-deep-dives/06a-trailing-and-escaping-closures.md)
>
> **你在哪里：**[05.6 · 闭包实战](06-onboarding-button-closure.md)的配套侧栏。那一篇顺带用到了这两个术语，这一篇把它们讲清楚。
> **读完本篇你会知道：**这两个术语回答的是不同的问题（一个关于*语法*，一个关于*生命周期*），如何分别识别它们，以及为什么只有其中一个会影响内存。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| ARC | Automatic Reference Counting | 自动引用计数 |
| API | Application Programming Interface | 应用程序编程接口 |
| VC | View Controller | 视图控制器 |
| UI | User Interface | 用户界面 |

| 术语 | 回答的问题 | 影响运行时行为吗？ |
|---|---|---|
| **尾随闭包（trailing closure）** | *闭包在调用里写在哪儿？* | 不影响。纯粹的语法糖。 |
| **逃逸闭包（escaping closure）** | *闭包能不能比接收它的函数活得更久？* | 影响。生命周期、内存和捕获规则都会变。 |

一个闭包可以两者都是、只是其一，或者都不是。`UIAction { ... }` 两者都是。

---

## 1. 尾随闭包（语法）

### 1.1 规则

如果函数的**最后**一个（或几个）参数是闭包，你可以把它们写在右括号**后面**，而不是括号里面。如果这样一来括号里空了，括号也可以省掉。

```swift
func perform(times: Int, work: () -> Void) { ... }

perform(times: 3, work: { print("hi") })   // ordinary call
perform(times: 3) { print("hi") }          // trailing closure — identical
```

```swift
UIAction(handler: { _ in ... })            // ordinary
UIAction() { _ in ... }                    // trailing
UIAction { _ in ... }                      // trailing, empty () dropped
```

每种写法编译出来的调用都完全一样。闭包的类型、生命周期和捕获都没有任何变化。

### 1.2 熟悉的例子

```swift
let doubled = numbers.map { $0 * 2 }
DispatchQueue.main.async { self.label.text = "done" }
UIView.animate(withDuration: 0.3) { view.alpha = 0 }
```

### 1.3 多个尾随闭包（Swift 5.3+）

第一个尾随闭包省略参数标签，后面的保留各自的标签：

```swift
UIView.animate(withDuration: 0.3) {
    view.alpha = 0
} completion: { _ in
    view.removeFromSuperview()
}
```

SwiftUI 读起来之所以是那个样子，靠的也是它：`Button { save() } label: { Text("Save") }`。

### 1.4 一个坑：条件语句

在 `if`、`guard` 或 `while` 的条件里，尾随闭包的 `{` 会和语句本身的 `{` 产生歧义。这时要用括号：

```swift
if numbers.contains(where: { $0 > 10 }) { ... }   // OK
if numbers.contains { $0 > 10 } { ... }           // warning/error: ambiguous
```

---

## 2. 逃逸闭包（生命周期）

### 2.1 定义

如果一个闭包参数可能在**接收它的函数返回之后**才被调用，它就是**逃逸**的。当函数做了下面两件事之一时就会这样：

- 把它**存**起来（存进属性、数组或另一个对象）；
- 把它**交给稍后才运行的异步工作**。

从 Swift 3 开始，闭包参数**默认是非逃逸的**。要允许逃逸，必须把参数标记为 `@escaping`：

```swift
final class Button {
    private var handler: (() -> Void)?

    func onTap(_ handler: @escaping () -> Void) {   // must be @escaping…
        self.handler = handler                        // …because it's stored
    }
}
```

去掉 `@escaping`，编译器就会拒绝：*"Assigning non-escaping parameter 'handler' to an @escaping closure."*

### 2.2 两种生命周期对照

```mermaid
sequenceDiagram
    participant Caller as 调用方
    participant F as 函数
    participant Store as 存储 / 异步

    Note over Caller,F: 非逃逸<br/>（如 map、forEach）
    Caller->>F: 传入闭包调用
    F->>F: 运行闭包（0..n 次）
    F-->>Caller: 返回
    Note over F: 闭包不复存在

    Note over Caller,Store: 逃逸（如 UIAction、<br/>async、completion<br/>handler）
    Caller->>F: 传入闭包调用
    F->>Store: 保存闭包
    F-->>Caller: 返回
    Note over Store: 闭包仍然活着
    Store->>Store: 稍后：运行闭包
```

| | 非逃逸（默认） | `@escaping` |
|---|---|---|
| 何时被调用？ | 只在函数调用期间 | 任何时候，可能很久以后 |
| 能被存起来吗？ | 不能 | 能 |
| 典型 API（Application Programming Interface，应用程序编程接口） | `map`、`filter`、`forEach`、`sort(by:)`、`withLock` | `UIAction`、`DispatchQueue.async`、`URLSession` 的 completion handler、`NotificationCenter.addObserver(forName:…)` |
| 必须显式写 `self.` 吗？ | 不必 | 必须（除非 `self` 是值类型或已经被捕获） |
| 循环引用风险 | 没有 | 有，如果它捕获了拥有它的对象 |
| 内存分配 | 可以留在栈上 | 它的上下文分配在堆上 |

### 2.3 逃逸为什么重要：捕获与内存

闭包会让它捕获的所有东西一直活着。对非逃逸闭包来说这无害，因为调用一返回就全部释放了。逃逸闭包则和存储它的对象活得一样久，它捕获的东西也就活那么久。

如果存储方（直接或间接地）被闭包捕获的某个对象所拥有，就会形成环：

```mermaid
flowchart LR
    VC[ViewController] -->|拥有| B[Button]
    B -->|存储| C[逃逸闭包]
    C -->|强捕获 self| VC
```

在 ARC（Automatic Reference Counting，自动引用计数）下，这个环里没有任何对象的引用计数能降到零。解决办法是捕获列表：

```swift
button.onTap { [weak self] in
    self?.save()
}
```

这正是 Swift 要求你在逃逸闭包里显式写 `self.` 的原因：它是一个视觉提示，提醒你想一想这次捕获。在非逃逸闭包里（`numbers.map { $0 + offset }`），`self.` 可写可不写，因为不存在循环风险。

> **经验法则：**看到「逃逸」，就该问一句：*谁存着这个闭包？闭包捕获的东西里，有没有谁拥有这个存储方？* 如果有，就用 `[weak self]`（能证明生命周期关系时也可以用 `unowned`，见 05.6 的 3.3 节）。

### 2.4 值得了解的边界情况

- **可选闭包隐式就是逃逸的。** `func f(_ c: (() -> Void)?)` 不需要写 `@escaping`；把闭包包进 `Optional` 本身就允许它逃逸。
- **存在属性里的闭包总是逃逸的**：它们没有可以被限定在内的那次函数调用。
- **`withoutActuallyEscaping(_:do:)`** 允许你把一个非逃逸闭包传给要求逃逸的 API，前提是你保证它实际上不会活过这次调用（运行时会检查）。
- **`async` 函数与 `Task { }`：**`Task` 的初始化方法接收的是逃逸闭包，所以同样的捕获推理也适用，只是运行时机不同。

---

## 3. 两者合在一起：UIAction { [weak self] _ in … }

```swift
UIAction { [weak self] _ in
    guard let window = self?.view.window else { return }
    RootRouter.finishOnboarding(in: window)
}
```

### 3.1 读懂闭包头 [weak self] _ in

每个带参数的闭包都是同一个形状：`{ [captures] parameters in body }`。这里每个位置的写法都有具体的理由：

```text
{  [weak self]     _          in     guard let window = ...
   └ capture list  └ parameter └ separator  └ body
```

| 符号 | 必须写吗？ | 为什么这样写 |
|---|---|---|
| `[weak self]` | 语法上可选，但这里需要 | 一个**捕获列表**：决定闭包*如何*持有外部的值。不写的话，`self` 会被强捕获。由于这个闭包是**逃逸**的（被按钮存着），强引用 `self` 会闭合 VC → button → action → 闭包 → VC 这个环。`weak` 把 `self` 变成一个 Optional，视图控制器被释放后它就变成 `nil`。 |
| `_` | **必须**有一个占位符 | 处理函数的类型是 `(UIAction) -> Void`，所以闭包**必须**接收一个参数。这段代码用不到它，`_` 表示「接收它，但不起名字」。写成不带参数的 `{ [weak self] in ... }` 会编译报错：*"Contextual type for closure argument list expects 1 argument."* 如果需要用它，就给它起名：`{ [weak self] action in ... }`。 |
| `in` | 只要有捕获列表或参数列表就必须写 | 把闭包头（捕获 + 参数）和闭包体分开。两者都没有的闭包，比如 `{ print("hi") }`，就不写 `in`。 |

顺序是固定的：捕获列表永远在最前面，然后是参数，然后是 `in`。

几个变体，看看各部分分别起什么作用：

```swift
UIAction { _ in ... }                        // no capture list: self captured strongly (leak risk here)
UIAction { [weak self] action in ... }       // parameter named, so you can use action.sender
UIAction { [weak self] (_: UIAction) in ... } // same as `_ in`, with the type spelled out
UIAction { [weak self] in ... }              // ✗ error: closure must take one argument
```

闭包头的写法和闭包是不是*尾随*的毫无关系。在 `UIAction(handler: { [weak self] _ in ... })` 里，你写的也是一模一样的 `[weak self] _ in`。`[weak self]` 之所以存在，是因为闭包是**逃逸**的；`_` 之所以存在，是因为**处理函数的类型**。

### 3.2 尾随与逃逸，套用到这里

| 方面 | 在这里的情况 |
|---|---|
| **尾随吗？** | 是。`handler:` 是最后一个参数，写在括号外面，空的 `()` 也省掉了。 |
| **逃逸吗？** | 是。声明是 `handler: @escaping UIActionHandler`；按钮存着这个 action，并在点击时运行闭包，那时 `viewDidLoad` 早就返回了。 |
| **尾随带来的结果** | 读起来更顺眼，仅此而已。 |
| **逃逸带来的结果** | 闭包比 `viewDidLoad` 活得久，所以（1）它必须在点击时才读取 `view.window`；（2）它必须弱捕获 `self`，以避免 VC → button → action → 闭包 → VC 这个环。 |

---

## 结论

- **尾随闭包** = 一种*写法*：把最后一个闭包参数写在 `)` 后面。它只改变代码的样子，从不改变行为。
- **逃逸闭包** = 一种*生命周期*：闭包因为被存储或被调度，可能在函数返回后才运行。Swift 要求用 `@escaping` 声明这一点，非逃逸是默认值。
- 只有逃逸闭包会产生循环引用，所以 Swift 强制你在里面显式写 `self.`，`[weak self]` 也只出现在 `UIAction` 这类逃逸回调里，而不会出现在 `map` 里。
- 看到一个闭包，就分开问两个问题：*它是怎么写的？*（尾随与否）以及*它活多久？*（逃逸与否）。

---
← [05.6 · 闭包实战](06-onboarding-button-closure.md) · 下一篇 → [06 · 完整演练](../06-walkthrough.md) · [概念地图](../03-concept-map.md)
