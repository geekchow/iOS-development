# 05.3 · UIScene 与 SceneDelegate

> 英文原文：[5.3 — UIScene & SceneDelegate](../../05-deep-dives/03-scenes-and-scenedelegate.md)
>
> **你在哪里：**第三篇深入专题，讲每个窗口这一层。
> **读完本篇你会知道：**场景和会话的区别，Info.plist 里的场景清单，SceneDelegate 的每个回调及其该放的代码，冷启动和热启动下的 URL，以及断开连接。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| XML | Extensible Markup Language | 可扩展标记语言 |
| SDK | Software Development Kit | 软件开发工具包 |
| UIKit | User Interface Kit | Apple 的 UI 框架 |

## 角色回顾
**负责：**你的 UI 的一个实例的生命周期，以及为这个实例构建窗口。**对应 LaunchLab 步骤：**4、5、8、9。

## 内部设计

### 场景与场景会话

| | `UIWindowScene`（场景） | `UISceneSession`（会话） |
|---|---|---|
| 是什么 | 活着的 UI 实例：内存、窗口、delegate | 持久记录：身份、角色、配置、恢复状态 |
| 寿命 | 在后台时可能被**断开连接**并释放 | 一直存在，直到用户关闭这个窗口 |
| iPhone 上 | 通常 1 个 | 通常 1 个 |
| iPad / Mac 上 | 每个窗口一个 | 每个窗口一个，包括当前不在内存里的窗口 |

可以把会话想成应用切换器里的一个「槽位」，场景则是当前填在这个槽位里的东西。系统可以为了省内存丢掉场景，之后再把一个新场景**重新连接**到同一个会话上，这时 `willConnectTo` 会再次被调用。

### Info.plist 里的场景清单

```xml
<key>UIApplicationSceneManifest</key>
<dict>
  <key>UIApplicationSupportsMultipleScenes</key><true/>   <!-- iPad/Mac multi-window -->
  <key>UISceneConfigurations</key>
  <dict>
    <key>UIWindowSceneSessionRoleApplication</key>
    <array>
      <dict>
        <key>UISceneConfigurationName</key><string>Default Configuration</string>
        <key>UISceneDelegateClassName</key><string>$(PRODUCT_MODULE_NAME).SceneDelegate</string>
        <!-- Optional: <key>UISceneStoryboardFile</key><string>Main</string> -->
      </dict>
    </array>
  </dict>
</dict>
```

- 应用是否采用场景生命周期，取决于这个清单**是否存在**。
- 如果设置了 `UISceneStoryboardFile`，UIKit 会在 `willConnectTo` 之前**替你**创建窗口和 storyboard 的初始视图控制器。如果没有设置（LaunchLab 就是这样），窗口需要你在代码里自己构建。

### SceneDelegate 回调

| 回调 | 何时触发 | 该放什么 |
|---|---|---|
| `scene(_:willConnectTo:options:)` | 场景被创建（启动、新窗口、重新连接） | 创建窗口和根视图控制器；处理 `connectionOptions`（URL、user activity、快捷操作、通知响应）；从 `session.stateRestorationActivity` 恢复状态 |
| `sceneWillEnterForeground(_:)` | 即将可见 | 撤销后台时做的事：刷新过期数据、重启定时器 |
| `sceneDidBecomeActive(_:)` | 可交互，开始接收输入 | 恢复游戏/媒体播放、启动相机等 |
| `sceneWillResignActive(_:)` | 被打断（来电、控制中心、应用切换器） | 暂停游戏/媒体播放 |
| `sceneDidEnterBackground(_:)` | 不可见 | 保存状态、释放共享资源，在系统截取快照之前隐藏敏感界面 |
| `sceneDidDisconnect(_:)` | 场景被释放（不一定是被关闭！） | 释放场景专属的资源；**不要删除用户数据**，会话可能还会回来 |
| `scene(_:openURLContexts:)` | **已连接时**打开了 URL | 深度链接（热启动） |
| `scene(_:continue:)` | **已连接时**收到 Handoff / 通用链接 | 通用链接（热启动） |
| `stateRestorationActivity(for:)` | 进入后台时 | 返回一个描述该窗口状态的 `NSUserActivity` |
| `windowScene(_:performActionFor:completionHandler:)` | 主屏幕快捷操作（热启动） | 快捷操作项 |

### 冷启动与热启动的入口

*URL 从哪里进来，取决于场景是否已经在运行？*

```mermaid
flowchart LR
  T[用户点击<br/>launchlab://lab] --> Q{场景已连接？}
  Q -->|"否（冷启动或<br/>重新连接）"| C["scene(_:willConnectTo:<br/>options:)<br/>connectionOptions<br/>.urlContexts"]
  Q -->|是| W["scene(_:openURLContexts:)"]
  C --> H[DeepLinkHandler]
  W --> H
```

通用链接（`connectionOptions.userActivities` 与 `scene(_:continue:)`）、快捷操作和通知响应也有同样的分叉。**务必把两条路径都交给同一个处理器。**

## 与其他部分的交互
- **← AppDelegate（[5.2](02-uiapplication-and-appdelegate.md)）：**由它返回的配置指定这个 delegate 类。
- **→ UIWindow（[5.4](04-window-and-root-view-controller.md)）：**用 `UIWindow(windowScene:)` 创建窗口，存到 `var window` 里，再调用 `makeKeyAndVisible()`。
- **→ 视图控制器（[5.5](05-view-controller-lifecycle.md)）：**场景事件**不会**作为视图控制器的出现事件转发下去。需要关心的视图控制器可以监听 `UIScene.willEnterForegroundNotification` 之类的通知（并用 `view.window?.windowScene` 过滤）。

## ⚓ 回到示例
- **第 5 步。** LaunchLab 的 `SceneDelegate.swift` 里的 `willConnectTo`：
  ```swift
  guard let windowScene = scene as? UIWindowScene else { return }
  let window = UIWindow(windowScene: windowScene)
  window.rootViewController = RootRouter.makeInitialRoot()
  self.window = window
  window.makeKeyAndVisible()
  if let url = connectionOptions.urlContexts.first?.url { DeepLinkHandler.handle(url, in: window) }
  ```
  Timeline：`Scene · willConnectTo (session: 3F2A9C1B…)`。
- **第 8 步。** 回主屏幕再回来：
  ```
  Scene  sceneWillResignActive
  Scene  sceneDidEnterBackground
  Scene  sceneWillEnterForeground
  Scene  sceneDidBecomeActive
  ```
  没有 AppDelegate 记录，也没有视图控制器记录。
- **第 9 步（热启动）。** `Scene · openURLContexts: launchlab://lab` → 切换到 Lab 标签页。
- **第 9 步（冷启动）。** 强制退出后，完整的启动序列会重新记录一遍，并在 `makeKeyAndVisible` 之后紧跟一条 `Scene · cold-launch URL: launchlab://lab`。`openURLContexts` **不会**出现。如果删掉处理 `connectionOptions` 的那一行，冷启动时的链接就会悄无声息地失效，这是一个非常常见的 bug。
- **断开连接。** 在 iPad 上打开第二个 LaunchLab 窗口，把它放到后台，再打开很多别的应用。最终会出现 `sceneDidDisconnect`；回到这个窗口时会记录 `willConnectTo`，而且**会话 id 不变**。

## 出错时的表现
| 情况 | 结果 |
|---|---|
| 忘了写 `self.window = window` | 窗口立即被释放 → 黑屏 |
| 只在 `openURLContexts` 里处理 URL | 冷启动时的深度链接被忽略 |
| 在 `sceneDidDisconnect` 里删除数据 | 用户回来时状态丢失；真正的关闭请用 `didDiscardSceneSessions` 处理 |
| 清单里配置了 storyboard，**又**在代码里构建窗口 | 出现两个窗口，或者根视图控制器被覆盖；二者只能选一种 |
| 缺少场景清单 | 应用走旧的 AppDelegate 生命周期。Apple 已宣布，用 iOS 26 之后的 SDK 构建的应用将必须采用场景 |

---
← [05.2 · UIApplication 与 AppDelegate](02-uiapplication-and-appdelegate.md) · 下一篇 → [05.4 · UIWindow 与根视图控制器](04-window-and-root-view-controller.md) · [概念地图](../03-concept-map.md)
