# 04 · 贯穿示例：一次构建、一次查词、一次 UI 测试

> 英文原文：[4 — The Running Example](../04-running-example.md)
>
> **你在哪里：**第四阶段。用一个场景浅浅地走一遍，本系列后面会反复回到它。
> **读完本篇你会知道：**一次构建和一次查词的编号步骤，以及每一步是哪个角色在台上。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| HTTPS | HyperText Transfer Protocol Secure | 安全超文本传输协议 |
| JSON | JavaScript Object Notation | JavaScript 对象表示法 |

## 4.1 示例项目

**AIPowerDict** 是一款 SwiftUI 词典应用。你输入或扫描一个英文单词，由大语言模型驱动的后端返回发音、释义、例句和词源；单词会缓存在本地、通过 iCloud 同步，并排进间隔重复的复习计划。它有五个标签页：查词（Lookup）、单词本（Word Book）、扫描（Scan）、复习（Review）、设置（Settings）。

## 4.2 三句话讲完场景

开发者在 Xcode 里按下 **Run**。应用在模拟器中启动，用户在查词页输入 **「serendipity」** 并提交。之后，一个 UI（User Interface，用户界面）测试自动把这次启动再走一遍。

这个场景覆盖了导航器里的每一个条目。下面的步骤按阶段编号：**B** 表示构建期（build），**R** 表示运行期（run），**T** 表示测试（test）；后面的文章会直接用这些编号引用它们。

## 4.3 构建期：从导航器到应用包

| 步骤 | 发生了什么 | 台上的角色 |
|---|---|---|
| **B1** | Xcode 读取 **scheme** `AIPowerDict`，它规定：用 Debug 配置构建 **target** `AIPowerDict`，然后启动它。 | 项目、target、scheme |
| **B2** | 按 `Package.resolved` 锁定的版本拉取并构建 **Sentry** 和 **TelemetryDeck** 两个包。 | 包依赖 |
| **B3** | `App`、`Views`、`ViewModels`、`Models`、`Services`、`Extensions` 下的所有 Swift 文件被编译成一个模块，再和包一起链接成一个可执行文件。 | 项目（Compile Sources 阶段） |
| **B4** | `Assets.xcassets` 被编译成 `Assets.car`，`Resources/` 里的文件被复制进应用包。 | 素材与资源 |
| **B5** | `Info.plist` 中的 `$(…)` 占位符被替换成构建设置的值，然后写入应用包。 | Info.plist 与 entitlements |
| **B6** | 用 `AIPowerDict.entitlements` 里列出的权限对应用包进行代码签名。结果以 `AIPowerDict.app` 的形式出现在 **Products** 下。 | Info.plist 与 entitlements；Products |

## 4.4 运行期：查询「serendipity」

| 步骤 | 发生了什么 | 台上的角色 |
|---|---|---|
| **R1** | iOS 读取应用包的 `Info.plist`，校验签名，启动可执行文件。执行流进入 `App/` 中的 `AIPowerDictApp`，它启动 Sentry 和 TelemetryDeck，创建共享服务和数据库容器。 | Info.plist；应用入口；包 |
| **R2** | `ContentView` 画出标签栏。「Lookup」这个标签文字来自 `Localizable.strings`；颜色来自素材目录和主题。 | 应用入口；素材与资源 |
| **R3** | 用户在 `LookupView` 中输入「serendipity」并提交。视图调用其 view model 上的 `lookupWord`，除此之外什么也不做。 | Views |
| **R4** | `WordLookupViewModel` 清理输入文本，询问数据库是否已缓存名为「serendipity」的 `Word`；未命中时，再问 `UsageTracker` 今天的额度是否还允许发请求。 | ViewModels；Models；Services |
| **R5** | `AIService` 对 HTTPS（HyperText Transfer Protocol Secure，安全超文本传输协议）请求签名并发往后端，再解码返回的 JSON（JavaScript Object Notation，JavaScript 对象表示法）。 | Services |
| **R6** | view model 填好一个 `Word` 模型对象并插入数据库，数据库把它存盘并同步到 iCloud。 | Models；entitlements（iCloud） |
| **R7** | 由于 view model 的属性变了，SwiftUI 重新绘制：加载指示器消失，`WordDetailView` 显示结果。同时一条分析事件经由 TelemetryDeck 发出。 | Views；Services；包 |

## 4.5 测试期

| 步骤 | 发生了什么 | 台上的角色 |
|---|---|---|
| **T1** | scheme 的 Test 动作构建 `AIPowerDictUITests.xctest`，以带特殊启动参数的独立进程启动应用，点遍界面，并检查屏幕上显示的内容。 | 产物与测试 |

## 4.6 一张图看完整个场景

*场景的每一步，是哪个角色在工作？*

```mermaid
sequenceDiagram
    autonumber
    participant Dev as 开发者
    participant X as Xcode（项目 + scheme）
    participant B as AIPowerDict.app
    participant iOS
    participant V as Views
    participant VM as ViewModel
    participant S as Services
    participant M as Models（数据库）

    Dev->>X: Run
    X->>X: B1-B5 解析包、<br/>编译、复制、处理
    X->>B: B6 签名并生成应用包
    X->>iOS: 安装并启动
    iOS->>B: R1 读取 Info.plist、<br/>校验签名、启动
    B->>V: R2 App 创建根视图
    Dev->>V: R3 输入 serendipity 并提交
    V->>VM: lookupWord
    VM->>M: R4 已缓存吗？
    M-->>VM: 没有
    VM->>S: R5 从后端获取
    S-->>VM: 解码后的结果
    VM->>M: R6 插入 Word
    VM-->>V: R7 状态变化，重绘
```

## 4.7 自测一下

不要往上翻：R3 运行的代码在哪个文件夹？R5 呢？是哪个文件让 R6 的 iCloud 同步得以进行？如果你能答出 `Views`、`Services` 和 `AIPowerDict.entitlements`，这张地图就已经立住了，接下来的深入解析会把细节一一填进去。

---
下一篇 → [5.1 · Project、Target 与 Scheme（英文）](../05-deep-dives/01-project-targets-and-schemes.md) · 返回[概念地图](03-concept-map.md)
