# 05.2 · UIApplication 与 AppDelegate

> 英文原文：[5.2 — UIApplication & AppDelegate](../../05-deep-dives/02-uiapplication-and-appdelegate.md)
>
> **你在哪里：**第二篇深入专题，讲进程层面这一层。
> **读完本篇你会知道：**`UIApplication` 负责什么，基于场景的应用里还剩哪些 AppDelegate 回调，`didFinishLaunchingWithOptions` 里该放什么、不该放什么，以及场景配置是怎么选出来的。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| APNs | Apple Push Notification service | Apple 推送通知服务 |
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| SDK | Software Development Kit | 软件开发工具包 |
| UIKit | User Interface Kit | Apple 的 UI 框架 |

## 角色回顾
**负责：**进程范围内的生命周期和决策，每个进程恰好一次。**对应 LaunchLab 步骤：**3、4。

## 内部设计

### UIApplication：很少需要继承的中枢
`UIApplication.shared` 是进程与系统之间的连接点：
- 运行主 run loop 并分发事件（触摸经由窗口分发；远程控制等系统事件则从这里进来）；
- 列出已连接的场景（`connectedScenes`）和打开着的会话（`openSessions`）；
- 提供应用级的功能：打开 URL 的 `open(_:)`、`registerForRemoteNotifications()`、`applicationIconBadgeNumber`（已弃用，改用 `UNUserNotificationCenter`）、`beginBackgroundTask`、`applicationState`。

它把*进程层面*的事件转发给它的 **delegate**，也就是你的 AppDelegate。

### 基于场景的应用里的 AppDelegate 回调

| 回调 | 何时触发 | 用来做什么 |
|---|---|---|
| `application(_:willFinishLaunchingWithOptions:)` | 非常早，在状态恢复之前 | 很少用到；放那些必须在恢复之前就绪的东西 |
| `application(_:didFinishLaunchingWithOptions:)` | 启动完成，**在任何场景连接之前** | 进程范围的初始化（见下文） |
| `application(_:configurationForConnecting:options:)` | 正在创建一个**新的**场景会话 | 选择使用哪个场景配置（即哪个 delegate 类） |
| `application(_:didDiscardSceneSessions:)` | 用户关闭了场景（常常在下次启动时才报告） | 删除你为这些会话保存的数据 |
| `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)` | APNs（Apple Push Notification service，Apple 推送通知服务）token 就绪 | 把 token 发给你的服务器 |
| `applicationWillTerminate(_:)` | 很少触发；挂起状态的应用被杀时不会调用 | 最后的清理机会（别依赖它） |

**使用场景后不再调用的：**`applicationDidBecomeActive`、`applicationWillResignActive`、`applicationDidEnterBackground`、`applicationWillEnterForeground`，以及 `application(_:open:options:)`。它们被对应的场景回调取代（见 5.3）。这是把老代码迁移到场景时最容易踩的坑。（`UIApplication.didBecomeActiveNotification` 等通知仍然会发出，但按场景划分的通知更精确。）

### didFinishLaunchingWithOptions 里该放什么

✅ **该放：**每个进程只做一次、需要尽早就绪、而且开销小的事：
- 崩溃上报和日志（这样才能捕获启动阶段的崩溃）；
- 依赖容器 / 服务定位器的初始化；
- `UNUserNotificationCenter.current().delegate = …`（必须在启动完成前设置，才能收到通知响应）；
- 全局的 `UIAppearance` 配置；
- 注册后台任务标识符（`BGTaskScheduler.register` 必须在启动完成前调用）。

❌ **不该放：**
- 创建窗口或根视图控制器：那是 SceneDelegate 的活；
- 网络请求、数据库迁移、在主线程上读大文件：推迟执行，或者挪到主线程之外；
- 任何按窗口划分的事情。

这个方法里的每一行代码，都夹在**点击和第一帧之间**。

### 选择场景配置

*UIKit 如何决定实例化哪个 SceneDelegate 类？*

```mermaid
flowchart TD
  N[需要一个<br/>新的场景会话] --> Q{AppDelegate 实现了<br/>configurationForConnecting？}
  Q -->|是| C["调用它 → 返回<br/>UISceneConfiguration<br/>(name:sessionRole:)"]
  Q -->|否| P[按会话角色使用<br/>Info.plist 的<br/>UISceneConfigurations]
  C --> L{"配置在代码里<br/>设置了 delegateClass？"}
  L -->|是| D[使用这个类]
  L -->|否| P2[按配置名称在<br/>Info.plist 中查找<br/>UISceneDelegateClassName]
  P --> D2[实例化 SceneDelegate，<br/>如有配置则加载<br/>storyboard]
  P2 --> D2
  D --> D2
```

可以借此为不同的角色或 activity 选择不同的 delegate，比如 iPad 上单独的「撰写」窗口，或者外接显示器的场景（`.windowExternalDisplayNonInteractive`）。

## 与其他部分的交互
- **← UIApplicationMain（[5.1](01-process-launch-and-main.md)）：**由它创建；在主 run loop 上被调用。
- **→ 场景（[5.3](03-scenes-and-scenedelegate.md)）：**提供配置；之后**所有 UI 生命周期都交给场景层**。
- **不直接连接**任何窗口或视图控制器。

## ⚓ 回到示例
- **第 3 步。** Timeline 显示：
  ```
  App · +165.2 ms   willFinishLaunchingWithOptions
  App · +165.9 ms   didFinishLaunchingWithOptions
  App · +166.8 ms   AppServices.configure() done
  ```
  `AppServices.configure()` 代表真实项目里的初始化，这里只是设置了一个全局 tint 颜色。如果你在里面加一句 `Thread.sleep(forTimeInterval: 1)`，后面每一行都会往后挪大约 1000 毫秒，启动屏也会多停留一秒。这就是在这里做事的直接代价。
- **第 4 步。** `App · configurationForConnecting (role: UIWindowSceneSessionRoleApplication)`。LaunchLab 返回 `UISceneConfiguration(name: "Default Configuration", sessionRole:)`，Info.plist 把这个名称映射到 `$(PRODUCT_MODULE_NAME).SceneDelegate`。
- **第 8 步。** Sam 切到后台时，**不会出现任何 AppDelegate 记录**，只有 Scene 记录。
- **之后的启动。** 如果 Sam 在 iPad 的应用切换器里关掉了 LaunchLab 的窗口，下次启动会记录 `didDiscardSceneSessions (n)`。

## 出错时的表现
| 情况 | 结果 |
|---|---|
| 采用场景后，`applicationDidBecomeActive` 里的代码不再执行 | 符合预期：把它挪到 `sceneDidBecomeActive` |
| `didFinishLaunching` 太慢 | 启动屏卡住；严重时被看门狗杀掉（`0x8badf00d`） |
| 配置名称和 Info.plist 对不上 | 没有 delegate：黑屏，控制台警告找不到配置 |
| 在场景应用里用 AppDelegate 创建窗口 | 窗口永远不会挂到场景上，所以不会显示 |

---
← [05.1 · 进程启动与 main](01-process-launch-and-main.md) · 下一篇 → [05.3 · UIScene 与 SceneDelegate](03-scenes-and-scenedelegate.md) · [概念地图](../03-concept-map.md)
