# 06 · 完整演练：一次构建、一次查词、一次测试的全景串讲

> 英文原文：[6 — Full Walkthrough](../06-walkthrough.md)
>
> **你在哪里：**第六阶段。把贯穿示例从头到尾再走一遍，这一次把各篇深入解析里的细节全部填进去。
> **读完本篇你会知道：**导航器里的每个条目如何参与同一次构建、同一次查词和同一次测试，并串成一个完整的故事。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| SPM | Swift Package Manager | Swift 包管理器 |
| HTTPS | HyperText Transfer Protocol Secure | 安全超文本传输协议 |
| JSON | JavaScript Object Notation | JavaScript 对象表示法 |
| HMAC | Hash-based Message Authentication Code | 基于哈希的消息认证码 |
| SHA | Secure Hash Algorithm | 安全哈希算法 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| ID | Identifier | 标识符 |

步骤编号沿用 [04 · 贯穿示例](04-running-example.md) 里的编号。

## 6.1 第一部分：构建期

*导航器里的每个条目最终变成了什么？由哪个工具完成？*

```mermaid
flowchart TB
    SCH["B1 Scheme AIPowerDict<br/>Run → Debug →<br/>target AIPowerDict"]
    SCH --> PKG["B2 SPM 解析依赖<br/>Sentry 8.58.0、<br/>TelemetryDeck 2.11.0<br/>来自 Package.resolved"]
    PKG --> SW["B3 swiftc 把 App、Views、<br/>ViewModels、Models、<br/>Services、Extensions 下<br/>约 80 个文件编译成一个模块"]
    SW --> LD["B3 ld 链接模块<br/>与 TelemetryDeck<br/>→ 可执行文件 AIPowerDict"]
    PKG --> EMB["嵌入 Sentry.framework<br/>→ Frameworks/"]
    SCH --> ACT["B4 actool 编译<br/>Assets.xcassets<br/>→ Assets.car + AppIcon PNG"]
    SCH --> CPY["B4 复制 Resources/<br/>→ *.lproj、config.plist、<br/>PrivacyInfo.xcprivacy"]
    SCH --> PL["B5 展开 Info.plist<br/>中的 $(…)<br/>→ com.geekchow.AIPowerDict、<br/>1.0.4 (11)"]
    LD --> SIGN
    EMB --> SIGN
    ACT --> SIGN
    CPY --> SIGN
    PL --> SIGN
    ENT["AIPowerDict.entitlements<br/>iCloud、推送"] --> SIGN["B6 codesign 封存应用包，<br/>嵌入 entitlements"]
    SIGN --> APP["Products/AIPowerDict.app"]
```

**B1.** 你按下 Run。Xcode 打开 `AIPowerDict.xcscheme`，找到 Run 动作，从中得知：用 Debug 配置、构建 target `AIPowerDict`、启动它的产物、内购走 `StoreKit.storekit`。构建设置按层级逐层解析，得到 `SWIFT_VERSION = 6.2`、`IPHONEOS_DEPLOYMENT_TARGET = 18.0`、`MARKETING_VERSION = 1.0.4`。

**B2.** 项目里登记了两条包依赖规则。`Package.resolved` 早已把版本钉死在 Sentry 8.58.0 和 TelemetryDeck 2.11.0，于是 SPM（Swift Package Manager，Swift 包管理器）把这两个精确版本拉进 `DerivedData` 并完成构建。

**B3.** Compile Sources 阶段把所有成员 Swift 文件作为一个模块交给 `swiftc`。`Views/Lookup/LookupView.swift`、`ViewModels/WordLookupViewModel.swift`、`Services/AIService.swift` 和 `Models/Word.swift` 此刻成了同一个编译单元的组成部分，文件夹名不复存在。链接器产出可执行文件 `AIPowerDict`：TelemetryDeck 的代码已经静态并入其中，另有一条指向 `Sentry.framework` 的加载引用。

**B4.** `actool` 把 `AppIcon.appiconset` 和 `AccentBlue.colorset` 编译成 `Assets.car` 和一组图标文件。Copy Bundle Resources 阶段把 `en.lproj/Localizable.strings`、`zh-Hans.lproj/…`、`zh-Hant.lproj/…`、`config.plist` 和 `PrivacyInfo.xcprivacy` 放到应用包的顶层。

**B5.** 处理 `Info.plist`：`$(PRODUCT_BUNDLE_IDENTIFIER)` 变成 `com.geekchow.AIPowerDict`，`$(MARKETING_VERSION)` 变成 `1.0.4`，`$(CURRENT_PROJECT_VERSION)` 变成 `11`。四条权限用途说明、`aipowerdict` URL（Uniform Resource Locator，统一资源定位符）scheme 以及 scene manifest 原样保留。

**B6.** `codesign` 先签 `Sentry.framework`，再签应用本身。它把每个文件的哈希写进 `_CodeSignature/CodeResources`，并把四个 entitlement 键嵌入可执行文件的签名中。`AIPowerDict.app` 出现在 Products 下。Xcode 安装它，并请模拟器启动。

## 6.2 第二部分：运行期

*用户查询「serendipity」时，每一道边界上传递了什么？*

```mermaid
sequenceDiagram
    autonumber
    participant iOS
    participant App as App/<br/>AIPowerDictApp
    participant V as Views/<br/>LookupView
    participant VM as ViewModels/<br/>WordLookupViewModel
    participant UT as Services/<br/>UsageTracker
    participant AI as Services/<br/>AIService
    participant DB as Models/ 经由<br/>ModelContext
    participant BE as 后端

    iOS->>App: R1 读取 Info.plist、校验签名、<br/>启动可执行文件 → @main
    App->>App: 启动 Sentry + TelemetryDeck，<br/>创建 5 个服务和 ModelContainer
    App->>V: R2 ContentView → LookupView，<br/>服务经 environment 注入
    Note over V: 标签标题取自<br/>Localizable.strings 的 tab.lookup
    V->>VM: R3 lookupWord("serendipity",<br/>modelContext, membership, usage)
    VM-->>V: isLoading = true → 加载指示器
    VM->>DB: R4 查询 text ==<br/>"serendipity" 的 Word
    DB-->>VM: 无结果
    VM->>UT: canLookup(isPremium:)?
    UT-->>VM: true，recordLookup()
    VM->>AI: R5 fetchWordCoreMeta / Defs，<br/>explain 各组（并行）
    AI->>BE: HTTPS POST，签名请求头，<br/>证书固定
    BE-->>AI: JSON
    AI-->>VM: WordCore…（Codable 结构体）
    VM->>DB: R6 插入 Word + SearchHistory
    DB-->>DB: 存盘，同步到 iCloud
    VM-->>V: R7 设置 currentWord、showDetail = true<br/>→ WordDetailView
    VM->>AI: （AnalyticsService）wordSearched<br/>→ TelemetryDeck
```

**R1.** iOS 从应用包的 `Info.plist` 读出 `CFBundleExecutable`，校验签名，加载 `Sentry.framework`，然后启动进程。执行流抵达 `@main struct AIPowerDictApp`。它的 `init()` 先用 `Config` 从 `config.plist` 读到的 ID（Identifier，标识符）启动 TelemetryDeck，再启动 Sentry。五个 `@State` 服务随之创建，`sharedModelContainer` 也按包含五种模型类型的 schema 建好。

**R2.** `body` 构建 `WindowGroup { ContentView() }`，并把各服务和模型容器注入进去。`ContentView` 创建 `lookupViewModel` 并显示 `LookupView`。每个标签的文字都由键 `tab.lookup` 及其同类键，按当前语言解析到对应的 `.lproj` 文件夹得来。

**R3.** 输入的文字通过绑定写进 `viewModel.searchText`。提交时调用 `lookupWord`，并传入视图从 environment 中取得的 `modelContext`、`MembershipService` 和 `UsageTracker`。视图的活儿到此为止。

**R4.** view model 把文本转成小写并去掉首尾空白，设置 `isLoading = true`（因为视图观察着这个属性，它会带着加载指示器重绘），然后执行一个以 `text` 为谓词的 `FetchDescriptor<Word>`。没有缓存。它询问 `usage.canLookup(isPremium: membership.isPremium)`，得到允许，于是调用 `usage.recordLookup()`。

**R5.** view model 并行发起若干个 `AIService` 调用。每个调用里，服务先通过 `Config` 读出后端地址，让 `RequestSigner` 计算 HMAC-SHA256（Hash-based Message Authentication Code + Secure Hash Algorithm 256，基于 SHA-256 的消息认证码）请求头，再经由一个以 `CertificatePinner` 为 delegate 的 `URLSession` 发出 HTTPS（HyperText Transfer Protocol Secure，安全超文本传输协议）请求。返回的 JSON（JavaScript Object Notation，JavaScript 对象表示法）被解码成 `Codable` 结构体。只要这里有任何一步失败，错误就会被抛回，view model 设置 `errorMessage`，视图显示重试页面，而不是进入 R7。

**R6.** view model 创建一个 `Word`，随着结果陆续到达，把发音、释义、例句和词源填进去，然后连同一条 `SearchHistory` 记录一起插入 `ModelContext`。SwiftData 把两者持久化。在真机上，容器的 `cloudKitDatabase: .private("iCloud.geekchow.aipowerdict")` 设置会把它们镜像到 iCloud；内核之所以放行，是因为签名里带着与之匹配的 entitlement。

**R7.** `currentWord` 赋值，`isLoading = false`，`showDetail = true`。SwiftUI 重绘：`WordDetailView` 滑入。它背后的最近搜索列表早已通过 `@Query` 自动更新。`AnalyticsService.wordSearched(source: .text, cacheHit: false)` 发出一条 TelemetryDeck 信号。

### 边缘流程：缓存命中

再查一次「serendipity」。R4 的查询返回已存储的 `Word`，view model 立即设置 `currentWord` 和 `showDetail`，然后直接返回。R5 和 R6 都不会发生：不消耗额度、不走网络、离线也能用。参与其中的只有 `Views`、`ViewModels` 和 `Models`。

## 6.3 第三部分：测试期

**T1.** 按下 ⌘U。scheme 的 Test 动作先构建应用（再走一遍 B1–B6），再把第二个 target 构建成 `AIPowerDictUITests.xctest`。一个 runner 进程以 `-AppleLanguages (zh-TW)` 参数启动应用。第二部分的 R1 和 R2 在应用内重演一遍，只是这次 `tab.lookup` 从 `zh-Hant.lproj` 解析。测试向无障碍（accessibility）系统询问是否存在静态文本「查詞」，得到肯定答复，测试通过。

## 6.4 每个条目都上过场

| 导航器条目 | 在哪一步看到它干活 |
|---|---|
| 项目与 scheme | B1 |
| `AIPowerDict.entitlements` | B6、R6 |
| `Assets.xcassets` | B4、R2 |
| `Info.plist` | B5、R1 |
| `App/` | R1、R2 |
| `Extensions/` | 在 B3 被编译；`Color(hex:)` 之类的辅助方法在 R2 绘制时被调用 |
| `Models/` | R4、R6 |
| `Resources/` | B4、R1（`config.plist`）、R2（本地化字符串） |
| `Services/` | R4、R5、R7 |
| `ViewModels/` | R3、R4、R6、R7 |
| `Views/` | R2、R3、R7 |
| `AIPowerDictUITests` | T1 |
| `Products` | B6 |
| `Package Dependencies` | B2、R1、R7 |

## 6.5 回顾

[第一阶段](01-why.md)点出了四股压力，这次演练逐一给出了回答。**输入很多，产物只有一个签过名的包**：一个 scheme 加一个 target，用六步把九十来个源文件和资源文件外加两个包，变成了 `AIPowerDict.app`。**先声明事实，再运行代码**：在 `@main` 执行之前，`Info.plist` 和 entitlements 就已告诉 iOS 该启动什么、该允许什么。**代码要好找**：一次用户操作按顺序穿过 View、ViewModel、Service 和 Model，每一层只做一类事；缓存命中的变体整整跳过了一层，其他层却毫无察觉。**复用与验证**：两个包分别承担崩溃上报和数据分析，一个独立的测试产物则从外部把启动过程重放了一遍。

---
下一篇 → [07 · 常见陷阱与下一步（英文）](../07-next-steps.md) · 返回[概念地图](03-concept-map.md)
