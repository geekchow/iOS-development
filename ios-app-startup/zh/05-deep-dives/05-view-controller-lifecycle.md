# 05.5 · 视图控制器的生命周期

> 英文原文：[5.5 — The View Controller Lifecycle](../../05-deep-dives/05-view-controller-lifecycle.md)
>
> **你在哪里：**第五篇深入专题，一个屏幕的一生。
> **读完本篇你会知道：**每个生命周期回调以及该在里面放什么，出现回调如何在容器之间传递，push、sheet、全屏三种呈现方式的区别，以及「回到前台不等于出现」这条规则。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| VC | View Controller | 视图控制器 |
| UI | User Interface | 用户界面 |
| UIKit | User Interface Kit | Apple 的 UI 框架 |

## 角色回顾
**负责：**一个屏幕的视图，以及它在被显示和隐藏时的反应。**对应 LaunchLab 步骤：**6、7、8、10。

## 内部设计

### 回调的先后顺序

*一个视图控制器完整的一生是什么样的？*

```mermaid
stateDiagram-v2
  state "已创建" as Created
  state "已加载" as Loaded
  state "正在出现" as Appearing
  state "可见" as Visible
  state "正在消失" as Disappearing
  state "已隐藏" as Hidden
  [*] --> Created: init(nibName:bundle:) /<br/>init(coder:)
  Created --> Loaded: loadView → viewDidLoad<br/>（只一次，首次访问<br/>.view 时）
  Loaded --> Appearing: viewWillAppear
  Appearing --> Appearing: viewIsAppearing →<br/>viewWillLayoutSubviews →<br/>viewDidLayoutSubviews
  Appearing --> Visible: viewDidAppear
  Visible --> Visible: 布局过程<br/>（旋转、尺寸变化）
  Visible --> Disappearing: viewWillDisappear
  Disappearing --> Hidden: viewDidDisappear
  Hidden --> Appearing: viewWillAppear<br/>（再次显示）
  Hidden --> [*]: deinit<br/>（没有强引用了）
```

| 回调 | 调用次数 | 该放什么 | 不该放什么 |
|---|---|---|---|
| `init` | 一次 | 保存依赖 | 访问 `view`（会导致视图提前加载） |
| `loadView` | 一次 | **仅当**你自己创建根视图时（`view = MyView()`）；这时不要调用 `super` | 其他任何东西 |
| `viewDidLoad` | 每次视图加载一次 | 构建子视图和约束、设置数据源、做绑定 | 依赖几何尺寸的代码（尺寸还不是最终值） |
| `viewWillAppear` | 每次即将出现时 | 刷新隐藏期间可能变化的数据；开始监听 | 重活（会拖慢转场） |
| `viewIsAppearing`（iOS 17 引入，向下兼容到 iOS 13） | 每次出现 | 需要在第一帧之前拿到**最终 trait 和几何尺寸**的工作，比如滚动到某一项 | |
| `viewWillLayoutSubviews` / `viewDidLayoutSubviews` | **很多次** | 手动调整 frame | 一次性初始化、开销大的工作 |
| `viewDidAppear` | 每次出现 | 启动动画、上报「页面浏览」埋点、成为第一响应者 | 用户在第一帧就需要看到的东西 |
| `viewWillDisappear` / `viewDidDisappear` | 每次消失 | 停止定时器和监听；保存编辑内容 | 假定视图控制器即将被释放（要检查 `isMovingFromParent` / `isBeingDismissed`） |
| `deinit` | 一次 | 最后的清理 | 主线程（main actor）上的 UI 工作 |

### 出现回调沿着树往下传

容器只把出现回调转发给**可见的**子视图控制器：
- `UITabBarController` → 当前选中标签页的导航控制器 → 它顶部的视图控制器。
- `UINavigationController` → 顶部的视图控制器。push 时，原来的顶部视图控制器收到 `viewWillDisappear`，新的那个收到 `viewWillAppear`。
- 自定义容器必须正确使用 `addChild` / `didMove(toParent:)`，否则子视图控制器收不到回调。

### 呈现方式决定了谁会「消失」

| 操作 | 呈现方会收到消失回调吗？ | 被呈现的视图控制器 |
|---|---|---|
| `push` | 会 | 加载 + 出现 |
| `present`，`.pageSheet` / `.formSheet`（iOS 13 起的默认样式） | **不会**，它留在 sheet 后面的层级里 | 加载 + 出现 |
| `present`，`.fullScreen` | **会** | 加载 + 出现 |
| 交互式下拉关闭 sheet，拉到一半又取消 | 被呈现的视图控制器先收到 `viewWillDisappear`，**然后**又收到 `viewWillAppear` | |

### 回到前台 ≠ 出现

**进入后台再回来，不会调用 `viewWillAppear` 或 `viewDidAppear`。** 视图控制器从来没有离开过视图层级，变化的只是*场景*的状态。如果某个页面必须在应用回来时刷新：

```swift
NotificationCenter.default.addObserver(
    self, selector: #selector(refresh),
    name: UIScene.willEnterForegroundNotification, object: view.window?.windowScene)
```
（要等视图已经在窗口里了再注册，比如在 `viewIsAppearing` 里，这样 `windowScene` 才不是 nil。或者传 `object: nil`，然后在处理函数里检查是哪个场景。）

## 与其他部分的交互
- **← 窗口 / 根视图控制器（[5.4](04-window-and-root-view-controller.md)）：**根视图控制器的回调来自窗口；子视图控制器的回调来自它们的容器。
- **⟂ 场景（[5.3](03-scenes-and-scenedelegate.md)）：**两个相互独立的层。场景状态关乎整个窗口，视图控制器的出现关乎它在层级中的位置。

## ⚓ 回到示例
- **第 6 步（启动）。** 一次典型的首次启动会记录：
  ```
  VC     OnboardingViewController.loadView
  VC     OnboardingViewController.viewDidLoad
  Window rootViewController = OnboardingViewController
  Window makeKeyAndVisible
  Scene  sceneWillEnterForeground
  VC     OnboardingViewController.viewWillAppear
  VC     OnboardingViewController.viewIsAppearing
  VC     OnboardingViewController.viewDidLayoutSubviews (first)
  Scene  sceneDidBecomeActive
  VC     OnboardingViewController.viewDidAppear
  ```
  （你的设备上 Scene 行和 VC 行的交错顺序可能略有不同，这正是不应该依赖这个顺序的原因。）
- **第 7 步（替换根视图控制器）。** 新手引导页：`viewWillDisappear` → `viewDidDisappear`。然后 `TimelineViewController`：`loadView` → `viewDidLoad` → `viewWillAppear` → … → `viewDidAppear`。`LifecycleLabViewController` **暂时什么都不记录**：标签页的内容是在第一次被选中时才惰性加载的。
- **第 8 步（回主屏幕再回来）。** 只有 Scene 行，正如上面的规则所说。
- **第 10 步（Lifecycle Lab）。**
  - *Push*：Lab `viewWillDisappear`，Detail `viewDidLoad`/`viewWillAppear`，……，Lab `viewDidDisappear`，Detail `viewDidAppear`。返回时顺序相反，Detail 被释放。
  - *Sheet*：只有 Detail 的记录。**Lab 不会消失。**
  - *全屏*：Lab 的 `viewWillDisappear`/`viewDidDisappear` 也会出现。

  （`LoggingViewController` 对每个视图控制器只记录*第一次* `viewDidLayoutSubviews`。每次布局都记的话，Timeline 会被刷屏。）

## 出错时的表现
| 情况 | 结果 |
|---|---|
| 在 `viewDidLoad` 里用 `view.bounds` 做布局 | 尺寸不对（bounds 还不是最终值）；改用 Auto Layout，或者放到 `viewIsAppearing` / `viewDidLayoutSubviews` |
| 把「回来时刷新」的代码放在 `viewWillAppear` | 回到前台时永远不会执行；改用场景通知 |
| 忘了调用 `super.viewWillAppear(animated)` 等 | 在容器和出现回调转发中引发隐蔽的 bug |
| 在 `init` 里访问 `view` | 视图提前加载，此时依赖还没设置好 |
| 在 `viewDidLayoutSubviews` 里做重活 | 滚动和旋转卡顿，因为它会被反复调用 |
| 循环引用（闭包强引用了 `self`） | `deinit` 永远不会执行，页面泄漏（完整示例见 [5.6，英文](../../05-deep-dives/06-onboarding-button-closure.md)） |

---
← [05.4 · UIWindow 与根视图控制器](04-window-and-root-view-controller.md) · 下一篇 → [5.6 · 闭包实战（英文）](../../05-deep-dives/06-onboarding-button-closure.md) · [概念地图](../03-concept-map.md)
