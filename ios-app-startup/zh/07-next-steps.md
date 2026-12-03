# 07 · 常见陷阱、SwiftUI 与下一步

> 英文原文：[Part 7 — Pitfalls, SwiftUI & Next Steps](../07-next-steps.md)
>
> **你在哪里：**实用附录。
> **读完本篇你会知道：**常见的启动错误，SwiftUI 的 `App` 如何对应到你已经学过的内容，如何测量启动耗时，以及用 LaunchLab 做的练习。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| DI | Dependency Injection | 依赖注入 |
| CI | Continuous Integration | 持续集成 |
| UI | User Interface | 用户界面 |
| VC | View Controller | 视图控制器 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| WWDC | Apple Worldwide Developers Conference | 苹果全球开发者大会 |
| TN | Technical Note | 技术说明 |
| UIKit | User Interface Kit | Apple 的 UI 框架 |

## 1. 这段代码该放哪儿？

| 我想要…… | 放在 |
|---|---|
| 初始化崩溃上报 / 数据分析 / DI（Dependency Injection，依赖注入） | `AppDelegate.didFinishLaunchingWithOptions` |
| 注册后台任务，设置通知 delegate | `AppDelegate.didFinishLaunchingWithOptions` |
| 创建窗口和第一屏 | `SceneDelegate.scene(_:willConnectTo:options:)` |
| 决定显示新手引导、登录页还是主界面 | 在 `willConnectTo` 里调用一个 router；之后再替换 `window.rootViewController` |
| 处理 URL / 通用链接 / 快捷操作 | `willConnectTo` 里的 `connectionOptions` **和**热启动回调**都要**处理 |
| 被打断时暂停媒体播放 | `sceneWillResignActive` |
| 保存状态 / 隐藏敏感内容 | `sceneDidEnterBackground` |
| 用户回来时刷新数据 | `sceneWillEnterForeground`（或在视图控制器里监听 `UIScene.willEnterForegroundNotification`） |
| 构建一个屏幕的视图 | `viewDidLoad` |
| 导航返回某个屏幕时刷新它 | `viewWillAppear` |
| 首次显示前依赖几何尺寸的初始化 | `viewIsAppearing` |
| 启动动画 / 记录页面浏览 | `viewDidAppear` |

## 2. 常见陷阱

| 陷阱 | 症状 | 解决办法 |
|---|---|---|
| 采用场景后还在用旧的应用级回调 | `applicationDidBecomeActive` 永远不被调用 | 挪到 `sceneDidBecomeActive` |
| SceneDelegate 里缺少 `var window`，或者窗口没有被保存 | 黑屏 | `self.window = window` |
| 冷启动时的深度链接被忽略 | 链接只在应用打开时才生效 | 读取 `connectionOptions` |
| 从后台回来时指望 `viewWillAppear` 刷新 | 数据过期 | 使用场景的前台通知 |
| 在 `didFinishLaunching` / `viewDidLoad` 里做繁重的同步工作 | 启动屏停留很久，被看门狗杀掉 | 推迟执行、挪到主线程之外、惰性加载 |
| 启动时在主界面上模态弹出新手引导 | 主界面一闪而过；重复加载 | 在 router 里选好根视图控制器 |
| 在 `sceneDidDisconnect` 里删除会话数据 | 用户回到一个空窗口 | 在 `didDiscardSceneSessions` 里删除 |
| 清单里配置了 storyboard，又用代码创建窗口 | 出现意料之外的 UI / 重复的窗口 | 二选一 |
| 动态框架太多 / `+load` 里做了太多事 | `main` 之前耗时很长 | 静态链接 / mergeable libraries；去掉 `+load` |

## 3. SwiftUI：同一套机制，不同的外表

```swift
@main
struct LaunchLabApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate   // optional
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()                          // ≈ root view controller
                .onOpenURL { url in /* cold AND warm links */ }
        }
        .onChange(of: scenePhase) { _, phase in    // ≈ SceneDelegate foreground/background
            print(phase)                           // .active / .inactive / .background
        }
    }
}
```

| UIKit | SwiftUI |
|---|---|
| `@main` AppDelegate → `UIApplicationMain` | `@main struct …: App`，底层仍然会启动一个 `UIApplication` |
| AppDelegate | `@UIApplicationDelegateAdaptor`（需要进程级回调时） |
| 场景清单 + SceneDelegate | `WindowGroup`（每个窗口一个）；用 `scenePhase` 表示状态 |
| `window.rootViewController` | `WindowGroup` 的根视图，由一个 `UIHostingController` 承载 |
| `connectionOptions` + `openURLContexts` | `.onOpenURL`，两种情况都能处理 |
| `viewWillAppear` / `viewDidAppear` | `.onAppear` / `.task`（语义相近但不完全相同） |

UIKit 和 SwiftUI 可以混用：在 LaunchLab 里，`UIHostingController(rootView:)` 可以充当根视图控制器；反过来，`UIViewControllerRepresentable` 能把 UIKit 带进 SwiftUI。

## 4. 测量启动耗时

- **Xcode Organizer → Launch Time：**来自用户设备的真实启动耗时。
- **Instruments → App Launch 模板：**把 `main` 之前（dyld、静态初始化）、`UIApplicationMain`、场景初始化和第一帧分别显示为独立的阶段。
- UI 测试里的 **`XCTApplicationLaunchMetric`**：在 CI（Continuous Integration，持续集成）中捕获启动耗时的退化。
- **MetricKit**（`MXAppLaunchMetric`）：生产环境中的启动耗时分布直方图。
- **LaunchLab 的 Timeline：**快速核对顺序和间隔。

常见目标：在较新的设备上约 400 毫秒内出第一帧；让 `main` 之前的部分尽量小；第一屏用不到的东西，一律不要放进 `didFinishLaunching`。

## 5. 用 LaunchLab 做练习

1. **测量初始化开销。** 在 `AppServices.configure()` 里加一句 `Thread.sleep(forTimeInterval: 0.5)`，看后面每个时间戳如何整体后移。然后把它挪进 `DispatchQueue.global().async`。
2. **冷启动与热启动链接。** 分别在应用运行时和杀掉应用之后执行 `xcrun simctl openurl booted launchlab://lab`，比较两份 Timeline。再注释掉处理 `connectionOptions` 的代码块，重复一遍。
3. **Sheet 与全屏。** 在 Lab 里比较呈现方分别收到了哪些记录。
4. **进入后台 ≠ 消失。** 回到主屏幕再回来，注意没有出现任何 VC 行。给 `TimelineViewController` 加一个 `UIScene.willEnterForegroundNotification` 监听并记录下来。
5. **多窗口（iPad 模拟器）。** 打开两个 LaunchLab 窗口。注意会有两条 `willConnectTo` 记录，会话 ID 各不相同，但 `didFinishLaunching` 只有一条。
6. **把根换成 SwiftUI。** 让 `RootRouter.makeMainInterface()` 返回 `UIHostingController(rootView: Text("Hello"))`。
7. **改用 storyboard。** 在清单里加上 `UISceneStoryboardFile`，删掉创建窗口的代码。现在根视图控制器是从哪里来的？

## 6. 延伸阅读

- Apple：*Managing your app's life cycle*、*Responding to the launch of your app*、*Specifying the scenes your app supports*、*Supporting multiple windows on iPad*。
- Apple：*TN3187: Migrating to the UIKit scene-based life cycle*（TN 即 Technical Note，技术说明）。
- Apple：*Reducing your app's launch time*。
- WWDC（Apple Worldwide Developers Conference，苹果全球开发者大会）：*Introducing Multiple Windows on iPad*（2019）、*Architecting Your App for Multiple Windows*（2019）、*Optimizing App Launch*（2019）、*What's new in UIKit*（2023，介绍 `viewIsAppearing`）。
- UIKit 文档：`UIViewController` 的「Managing the view」和「Responding to view-related events」两节。

---
← [06 · 完整演练](06-walkthrough.md) · [00 · 系列导读](00-overview.md) · [概念地图](03-concept-map.md)
