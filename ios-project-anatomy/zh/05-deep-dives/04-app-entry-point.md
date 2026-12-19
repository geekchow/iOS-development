# 05.4 · App 文件夹：程序入口与全局装配

> 英文原文：[5.4 — The App Folder: Entry Point and Wiring](../../05-deep-dives/04-app-entry-point.md)
>
> **你在哪里：**第四篇深入专题。这是第一个代码文件夹，也是最小的一个。
> **读完本篇你会知道：**程序从哪里进入你的代码，`App/` 里该放什么，以及全局共享的对象如何送到每一个界面。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| ID | Identifier | 标识符 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| DI | Dependency Injection | 依赖注入 |

## 角色回顾

**负责：**程序入口，以及全应用级对象的组装。**对应示例步骤：**R1、R2。

## 内部设计

`App/` 里只有两个文件：

| 文件 | 内容 |
|---|---|
| `AIPowerDictApp.swift` | 带 `@main` 的类型：启动工作、共享服务、数据库容器、窗口 |
| `ContentView.swift` | 根视图：承载所有功能界面的五标签页外壳 |

### @main：唯一的入口

```swift
@main
struct AIPowerDictApp: App {
    @State private var languageManager   = LanguageManager()
    @State private var membershipService = MembershipService()
    @State private var usageTracker      = UsageTracker()
    @State private var streakService     = StreakService()
    @State private var referralService   = ReferralService(aiService: AIService())

    static var sharedModelContainer: ModelContainer = { … }()

    init() {
        TelemetryDeck.initialize(config: …)
        SentrySDK.start { options in options.dsn = Config.sentryDSN }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(languageManager)
                .environment(membershipService)
                .environment(usageTracker)
                .environment(streakService)
                .environment(referralService)
                .onOpenURL { url in … }
        }
        .modelContainer(Self.sharedModelContainer)
    }
}
```

一个 target 里只能有一个类型标注 `@main`。它标出进程把控制权交给你代码的那个位置。在 SwiftUI 应用里，这个类型遵循 `App` 协议；在 UIKit 应用里，对应的是 `AppDelegate`。系统在这一点之前和周围都做了什么，是 [iOS 应用启动入门系列](../../../ios-app-startup/zh/00-overview.md) 的主题。

这一个文件干了四件事，而且四件都是**装配**，不是功能：

| 工作 | 代码 | 为什么放在这里 |
|---|---|---|
| 启动崩溃上报和数据统计 | `init()` | 必须最先运行，才能捕获启动阶段的崩溃 |
| 创建长生命周期的服务 | 那几个 `@State` 属性 | 整个应用生命周期内只有一个实例 |
| 创建数据库容器 | `sharedModelContainer` | 列出所有模型类型；选择存磁盘、存内存还是存 iCloud |
| 搭建窗口并注入一切 | `body` | 唯一同时认识这些服务和根视图的地方 |

### 通过 environment 做依赖注入

那些 `.environment(…)` 调用把每个服务放进 SwiftUI 的 **environment**（环境）里。它是一张沿视图树向下传递的查找表，下面任何一个视图都可以按类型取用：

```swift
// Views/Lookup/LookupView.swift
@Environment(\.modelContext)     private var modelContext
@Environment(MembershipService.self) private var membership
@Environment(UsageTracker.self)      private var usage
```

这就是 SwiftUI 版的 DI（Dependency Injection，依赖注入）。*在 `App/` 里创建的对象，是怎么到达好几层之下的界面的？*

```mermaid
flowchart TB
    A["AIPowerDictApp<br/>创建服务与容器"] -->|".environment(…)<br/>.modelContainer(…)"| CV["ContentView<br/>标签页外壳"]
    CV --> L["LookupView"]
    CV --> W["WordBookView"]
    CV --> R["ReviewSessionView"]
    CV --> S["SettingsView"]
    L -.->|"@Environment"| A
    S -.->|"@Environment"| A
```

没有哪个视图自己构造服务，也没有哪个中间层视图需要帮忙往下传。到底存在哪些具体对象，只有 `App/` 说了算。这就是它在[概念地图](../03-concept-map.md)的分层图里位于最顶层的原因：它可以认识所有人，而谁都不需要认识它。

### 根视图

`ContentView` 定义了各个标签页（`lookup`、`wordBook`、`scan`、`review`、`settings`），持有那些需要在切换标签页时保留状态的 view model，并摆放每个功能的顶层视图：

```swift
@State private var lookupViewModel = WordLookupViewModel()
…
LookupView(resetToken: lookupResetToken, viewModel: lookupViewModel)
```

它放在 `App/` 而不是 `Views/`，是因为它是外壳，而不是某个功能。也有团队把它放进 `Views/`，两种做法都可以。

## 交互关系

- **→ Services（05.6）：**由它创建，并由它决定生命周期。
- **→ Models（05.6）：**每个 `@Model` 类型都要登记到容器的 schema 里。不在这份清单上的模型无法被存储。
- **→ Packages（05.7）：**整个项目只有三个文件导入第三方包，它是其中之一（另外两个是 `AnalyticsService.swift` 和 `AIService.swift`）。
- **← Info.plist（05.2）：**正是那里声明的 URL（Uniform Resource Locator，统一资源定位符）scheme，才让 `.onOpenURL` 得以触发（见 [05.2](02-info-plist-and-entitlements.md)）。

## ⚓ 回到示例

**R1.** iOS 启动可执行文件之后，`AIPowerDictApp.init()` 开始运行：先用从 `config.plist` 读出的 ID（Identifier，标识符）初始化 TelemetryDeck，然后是 Sentry。接着创建五个服务。`sharedModelContainer` 用 schema `[Word, WordCategory, ReviewRecord, SearchHistory, DailyReviewActivity]` 构建；在真机上它连接私有 iCloud 数据库，在模拟器里则只存本地：

```swift
#if targetEnvironment(simulator)
    cloudKitDatabase: .none
#else
    cloudKitDatabase: .private("iCloud.geekchow.aipowerdict")
#endif
```

**R2.** 计算 `body`：得到一个 `WindowGroup`，里面是注入了一切的 `ContentView`。`ContentView` 创建 `lookupViewModel`，并把 `LookupView` 作为第一个标签页显示出来。从这一刻起，`App/` 就退场了，登台的是它创建的那些对象。

## 故障表现

| 症状 | 原因 |
|---|---|
| 崩溃：「No Observable object of type UsageTracker found」 | 某个视图向 environment 索要一个 `App/` 从未注入的对象（常见于预览或测试）。 |
| 启动时在创建 `ModelContainer` 处崩溃 | 已存储的数据和模型定义对不上，或者违反了 CloudKit 的规则（例如一个非可选属性没有默认值）。 |
| 启动慢 | `init()` 里的同步工作太多。只保留那些必须在第一帧之前完成的事。 |
| 「'main' attribute can only apply to one type in a module」 | target 里有两个 `@main` 类型。 |

---
← [05.3 · 资源与素材](03-assets-and-resources.md) · 下一篇 → [5.5 · Views 与 ViewModels（英文）](../../05-deep-dives/05-views-and-viewmodels.md) · 返回[概念地图](../03-concept-map.md)
