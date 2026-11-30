# 05.4 · UIWindow 与根视图控制器

> 英文原文：[5.4 — UIWindow & the Root View Controller](../../05-deep-dives/04-window-and-root-view-controller.md)
>
> **你在哪里：**第四篇深入专题，UI 树从这里开始。
> **读完本篇你会知道：**窗口做什么，「key and visible」是什么意思，根视图控制器负责什么，常见的根结构，以及如何安全地替换根视图控制器。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| UIKit | User Interface Kit | Apple 的 UI 框架 |

## 角色回顾
**负责：**窗口承载一个场景的全部 UI；根视图控制器是窗口所显示内容的唯一负责人。**对应 LaunchLab 步骤：**5、7、9。

## 内部设计

### UIWindow
- 一个 `UIView` 子类，位于**场景视图层级的最顶端**。它本身没有任何可见的外观。
- 属于某一个 `UIWindowScene`（`UIWindow(windowScene:)`）。场景在 `windowScene.windows` 里维护窗口列表。
- **Key window：**接收键盘输入和非触摸事件的那个窗口。**`makeKeyAndVisible()`** = 显示它 + 让它成为 key window。
- 通过命中测试（hit testing）把触摸分发到它的视图层级里。
- 一个场景可以有额外的窗口（比如 `windowLevel` 更高的调试浮层），但通常只有一个是主窗口。

### 根视图控制器的职责
`window.rootViewController` 不只是「第一屏」。UIKit 在这些事情上都依赖它：

| 职责 | 为什么离不开根视图控制器 |
|---|---|
| 填满窗口 | 根视图控制器的视图会被调整到窗口的 bounds 大小 |
| 安全区域、旋转、size class、trait 变化 | 先从窗口传给根视图控制器，再往下传给子视图控制器 |
| 状态栏 / Home 指示条样式 | 系统询问根视图控制器，它可以转交给某个子视图控制器（`childForStatusBarStyle`） |
| 模态呈现 | 呈现关系锚定在根视图控制器的层级里 |
| 出现回调 | 子视图控制器能收到 `viewWillAppear` 等回调，是因为根视图控制器把它们转发了下去 |

所以，**UI 一律放在根视图控制器下面**。不要直接往窗口上加视图。

### 常见的根结构

*典型的根层级长什么样？*

```mermaid
flowchart TB
  subgraph A["单一流程"]
    W1[UIWindow] --> N1[UINavigationController] --> V1[ListVC] --> V1b[DetailVC]
  end
  subgraph B["标签页（LaunchLab）"]
    W2[UIWindow] --> T2[UITabBarController]
    T2 --> N2a[UINavigationController] --> V2a[TimelineVC]
    T2 --> N2b[UINavigationController] --> V2b[LifecycleLabVC]
  end
  subgraph C["iPad / Mac"]
    W3[UIWindow] --> S3[UISplitViewController]
    S3 --> P3[侧边栏]
    S3 --> D3[详情]
  end
```

经验法则：**标签栏在外，导航控制器在内**（每个标签页一个）。反过来就不对了。

### 选择和替换根视图控制器

很多应用有好几种顶层状态：新手引导、登录、主界面、维护页面。常见的做法有两种：

1. **替换根视图控制器**（LaunchLab 的做法）：`window.rootViewController = newRoot`，可以再包一层 `UIView.transition(with:duration:options:animations:)` 做过渡动画。旧的层级会被移除，如果没有别的地方持有它，就会被释放。
2. **固定的容器根视图控制器：**一个自定义容器视图控制器一直作为根，在它内部切换子视图控制器。需要自定义转场或常驻浮层时很有用。

避免「启动时在主界面上模态弹出新手引导」。这样会同时加载两套层级，先闪一下主界面，dismiss 的逻辑也会变复杂。

把这个决策集中放在**一个地方**（router 或 coordinator），不要分散在 SceneDelegate 和各个视图控制器里。

## 与其他部分的交互
- **← SceneDelegate（[5.3](03-scenes-and-scenedelegate.md)）：**窗口在那里被创建、保存，并成为 key window。
- **→ 视图控制器（[5.5](05-view-controller-lifecycle.md)）：**设置根视图控制器并让窗口可见，会触发根视图控制器的 `loadView`/`viewDidLoad`，接着是出现回调。替换根视图控制器时，旧的那个会收到消失回调。

## ⚓ 回到示例
- **第 5 步。** 因为 `hasCompletedOnboarding` 为 false，`RootRouter.makeInitialRoot()` 返回 `OnboardingViewController`。Timeline：
  ```
  VC      OnboardingViewController.loadView
  VC      OnboardingViewController.viewDidLoad
  Window  rootViewController = OnboardingViewController
  Window  makeKeyAndVisible
  ```
  LaunchLab 是在赋值*之后*才写下 `Window` 那一行的，但 `viewDidLoad` 却出现在它上面。给窗口赋一个根视图控制器，通常就足以让窗口去索取根视图控制器的视图，从而触发加载。无论如何，等 `makeKeyAndVisible` 返回时，`viewDidLoad` 一定已经执行过了。不要依赖它发生的确切时刻。
- **第 7 步。** 点击 *Get started* → `RootRouter.finishOnboarding(in:)`：
  ```swift
  UIView.transition(with: window, duration: 0.35, options: .transitionCrossDissolve) {
      window.rootViewController = main   // UITabBarController
  }
  ```
  Timeline：`Window · rootViewController → UITabBarController`，然后新手引导页消失，Timeline 页面加载并出现。
- **第 9 步（新手引导期间的冷启动链接）。** `DeepLinkHandler` 发现根视图控制器不是 `UITabBarController`，于是先完成新手引导（替换根视图控制器），再选中第 1 个标签页。处理深度链接时，常常需要**先调整根视图控制器**。
- **Lab 里的「Replace root with onboarding」按钮。** 把根视图控制器换回去。可以观察到标签栏里的视图控制器收到 `viewWillDisappear`/`viewDidDisappear`。

## 出错时的表现
| 情况 | 结果 |
|---|---|
| 没有设置根视图控制器 | 黑屏；控制台输出 *"Application windows are expected to have a root view controller…"* |
| 窗口没有被持有 | 立刻消失 |
| 直接往 `window` 上加视图 | 收不到旋转、安全区域和出现回调；还会被模态页面盖住 |
| 有模态页面时替换根视图控制器 | 先 dismiss 已呈现的视图控制器，否则被呈现的那个可能泄漏或触发警告 |
| 把标签栏放在导航控制器里面 | push 时标签栏消失；返回行为很别扭 |

---
← [05.3 · UIScene 与 SceneDelegate](03-scenes-and-scenedelegate.md) · 下一篇 → [05.5 · 视图控制器的生命周期](05-view-controller-lifecycle.md) · [概念地图](../03-concept-map.md)
