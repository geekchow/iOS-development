# 06 · 完整演练：一次 LaunchLab 启动的全过程

> 英文原文：[Part 6 — Full Walkthrough: One LaunchLab Launch, End to End](../06-walkthrough.md)
>
> **你在哪里：**第六阶段。把贯穿示例按完整深度重放一遍，串起全部六篇深入专题。
> **读完本篇你会知道：**从点击到第一帧乃至之后的每一跳，每一跳运行的代码，以及它在 Timeline 上留下的那一行记录。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| dyld | Dynamic Link Editor | 动态链接器 |
| dylib | Dynamic Library | 动态库 |
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| UIKit | User Interface Kit | Apple 的 UI 框架 |

## 带注解的完整序列

*Sam 的首次启动、替换根视图控制器、一次后台往返，以及深度链接，所有参与者都在图里。*

```mermaid
sequenceDiagram
  autonumber
  participant Sys as 系统 / dyld
  participant M as main.swift
  participant UIApp as UIApplication
  participant AD as AppDelegate
  participant SD as SceneDelegate
  participant W as UIWindow
  participant VC as 视图控制器

  Sys->>Sys: 启动屏、创建进程、<br/>加载 dylib、静态初始化
  Sys->>M: main()<br/>[Process · main() entered]
  M->>UIApp: UIApplicationMain(…,<br/>"AppDelegate")
  UIApp->>AD: willFinishLaunching /<br/>didFinishLaunching [App 行]
  AD->>AD: AppServices.configure()
  UIApp->>AD: configurationForConnecting<br/>→ "Default Configuration"
  UIApp->>SD: init + willConnectTo<br/>[Scene · willConnectTo]
  SD->>W: UIWindow(windowScene:)
  SD->>W: rootViewController<br/>= OnboardingVC
  W->>VC: Onboarding loadView、<br/>viewDidLoad
  SD->>W: makeKeyAndVisible<br/>[Window 行]
  UIApp->>SD: sceneWillEnterForeground
  W->>VC: Onboarding viewWillAppear<br/>→ viewIsAppearing → 布局
  UIApp->>SD: sceneDidBecomeActive
  W->>VC: Onboarding viewDidAppear
  Sys-->>Sys: 第一帧。启动完成。
  VC->>W: 「Get started」→<br/>root = UITabBarController
  W->>VC: Onboarding 消失；<br/>Timeline 加载并出现
  UIApp->>SD: resignActive →<br/>didEnterBackground →<br/>willEnterForeground →<br/>didBecomeActive
  UIApp->>SD: openURLContexts<br/>(launchlab://lab) → 标签页 1
```

## 逐步拆解

### ① 点击 → main（→ 5.1）
SpringBoard 显示来自 `UILaunchScreen` 的启动屏。内核在校验代码签名后创建进程，dyld 加载 LaunchLab 以及 UIKit、Foundation 和 `os`，应用 fixup，运行静态初始化器。然后 `main.swift` 执行第一行：

```
Process · +142.7 ms   main() entered
```
这 142.7 毫秒完全是 `main` 之前的开销，从内核记录的进程启动时间算起。

### ② UIKit 接手（→ 5.1、5.2）
`UIApplicationMain` 创建 `UIApplication.shared` 和一个 `AppDelegate`，读取 Info.plist，启动主 run loop。最先到来的 delegate 回调：

```
App · +165.2 ms   willFinishLaunchingWithOptions
App · +165.9 ms   didFinishLaunchingWithOptions
App · +166.8 ms   AppServices.configure() done
```
这里只做进程范围的初始化，而且保持轻快。这里没有窗口。

### ③ 配置一个场景（→ 5.2、5.3）
系统需要为一个角色为 `UIWindowSceneSessionRoleApplication` 的新会话提供 UI：

```
App · +167.4 ms   configurationForConnecting (role: UIWindowSceneSessionRoleApplication)
```
LaunchLab 返回 `"Default Configuration"`。Info.plist 把它映射到 `LaunchLab.SceneDelegate`，并且没有配置 storyboard，于是 UIKit 实例化 `SceneDelegate` 和一个 `UIWindowScene`。

### ④ 构建窗口和根视图控制器（→ 5.3、5.4、5.5）
```
Scene  · +168.1 ms  willConnectTo (session: 3F2A9C1B…)
VC     · +168.9 ms  OnboardingViewController.loadView
VC     · +170.4 ms  OnboardingViewController.viewDidLoad
Window · +170.6 ms  rootViewController = OnboardingViewController
Window · +171.3 ms  makeKeyAndVisible
```
- `UIWindow(windowScene:)` 把窗口绑定到这个场景。
- `RootRouter.makeInitialRoot()` 检查 `UserDefaults`，选中新手引导页。
- 赋值根视图控制器会加载它的视图（`loadView` → `viewDidLoad`，新手引导页在这里构建它的 stack view）。
- `self.window = window` 持有窗口；`makeKeyAndVisible()` 显示它并让它成为 key window。
- 这一次 `connectionOptions.urlContexts` 是空的，所以没有深度链接。

### ⑤ 进入前台、出现、第一帧（→ 5.3、5.5）
```
Scene  · sceneWillEnterForeground
VC     · OnboardingViewController.viewWillAppear
VC     · OnboardingViewController.viewIsAppearing
VC     · OnboardingViewController.viewDidLayoutSubviews (first)
Scene  · sceneDidBecomeActive
VC     · OnboardingViewController.viewDidAppear
```
渲染服务画出第一帧，启动屏被替换。**启动到此结束。** 从 ① 到这里的全部过程，就是 Xcode Organizer 报告的启动耗时。

### ⑥ 替换根视图控制器（→ 5.4、5.5、5.6）
点击 *Get started* → `RootRouter.finishOnboarding(in:)` 保存标记，并以交叉溶解动画把窗口的根换成一个新的 `UITabBarController`：
```
Window · rootViewController → UITabBarController
VC     · OnboardingViewController.viewWillDisappear
VC     · TimelineViewController.loadView
VC     · TimelineViewController.viewDidLoad
VC     · TimelineViewController.viewWillAppear
…
VC     · OnboardingViewController.viewDidDisappear
VC     · TimelineViewController.viewDidAppear
```
新手引导页被释放（再没有别的东西引用它；保证这一点的正是按钮闭包里的 `[weak self]`，见 [05.6](05-deep-dives/06-onboarding-button-closure.md)）。Lab 标签页的视图控制器还没有加载：标签页内容是惰性加载的。

### ⑦ 进入后台再回来（→ 5.3、5.5）
```
Scene · sceneWillResignActive
Scene · sceneDidEnterBackground
Scene · sceneWillEnterForeground
Scene · sceneDidBecomeActive
```
没有 `App` 行（基于场景的应用收不到应用级的前台回调），也没有 `VC` 行（回到前台 ≠ 出现）。

### ⑧ 深度链接（→ 5.3、5.4）
- **热启动：**`Scene · openURLContexts: launchlab://lab`。`DeepLinkHandler` 发现根是标签栏，于是设置 `selectedIndex = 1`。Lab 视图控制器这时才第一次加载并出现。
- **冷启动：**强制退出后，①–④ 重新跑一遍，`Scene · cold-launch URL: launchlab://lab` 紧跟在 `makeKeyAndVisible` 之后出现。因为新手引导已经完成，根已经是标签栏了；如果还没完成，处理器会先替换根视图控制器。

### ⑨ Lifecycle Lab（→ 5.5）
push、sheet 和全屏呈现会产生三种不同的消失模式。只有 sheet 这种情况下，呈现方会**留下来**。

## 回顾：问题已解决

第 1 篇要求一种设计：能从点击快速走到第一帧，把进程层面的事和窗口层面的事分开，并让每个窗口能各自独立地诞生、消亡和恢复。LaunchLab 的 Timeline 展示了每一块各司其职：

| 需求 | LaunchLab 里由谁负责 |
|---|---|
| 加载代码，启动事件循环 | 系统 + dyld + `main` → `UIApplicationMain` |
| 每个进程只做一次的初始化 | `AppDelegate.didFinishLaunchingWithOptions` |
| 为新窗口选择 UI 配置 | `AppDelegate.configurationForConnecting` + Info.plist 场景清单 |
| 构建一个窗口的 UI，响应它的前台/后台切换 | `SceneDelegate` |
| 屏幕上所有内容的唯一负责人 | `UIWindow.rootViewController`，由 `RootRouter` 负责替换 |
| 每个屏幕的初始化和可见性 | 视图控制器生命周期 |
| 两种状态下到来的 URL | `connectionOptions`（冷启动）+ `openURLContexts`（热启动）→ 同一个处理器 |

---
← [05.6 · 闭包实战](05-deep-dives/06-onboarding-button-closure.md) · 下一篇 → [07 · 常见陷阱、SwiftUI 与下一步](07-next-steps.md) · [概念地图](03-concept-map.md)
