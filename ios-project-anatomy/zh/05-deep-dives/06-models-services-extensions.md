# 05.6 · Models、Services 与 Extensions：代码的底层

> 英文原文：[5.6 — Models, Services and Extensions](../../05-deep-dives/06-models-services-extensions.md)
>
> **你在哪里：**第六篇深入专题。代码的最底几层：数据、外部世界，以及各种小工具。
> **读完本篇你会知道：**模型是什么、如何存储；什么样的东西算服务；`Extensions/` 文件夹又是干什么用的。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| JSON | JavaScript Object Notation | JavaScript 对象表示法 |
| TTS | Text To Speech | 文本转语音 |
| OCR | Optical Character Recognition | 光学字符识别 |
| API | Application Programming Interface | 应用程序编程接口 |
| SDK | Software Development Kit | 软件开发工具包 |
| HTTPS | Hypertext Transfer Protocol Secure | 安全超文本传输协议 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| HMAC | Hash-based Message Authentication Code | 基于哈希的消息认证码 |
| SHA | Secure Hash Algorithm | 安全哈希算法 |

## 角色回顾

**Models 负责：**应用数据的形状。**Services 负责：**访问界面之外的一切：网络、语音、内购、数据统计。**Extensions 负责：**给已有类型添加的小功能。**对应示例步骤：**R4、R5、R6、R7。

## 内部设计

### Models：名词

```
Models/
├── Word.swift                 核心实体
├── WordCategory.swift         用户自定义的单词分组
├── ReviewRecord.swift         单个单词的间隔重复状态
├── SearchHistory.swift        搜过什么、什么时候搜的
├── DailyReviewActivity.swift  每天的复习次数
└── TrendingModels.swift       后端返回的热词数据的形状
```

模型描述的是*一个东西是什么*，它对界面和网络一无所知：

```swift
// Models/Word.swift
@Model
final class Word {
    var text: String = ""
    var ipaUK: String?
    var definitions: [DefinitionSense] = []
    var isSaved: Bool = false
    var category: WordCategory?      // relationship
    var reviewRecord: ReviewRecord?  // relationship
    var dateAdded: Date = Date()
}
```

`@Model` 宏来自 **SwiftData**，Apple 的持久化框架。它把一个普通的类变成可存储的类：插入到 `ModelContext` 里的实例会被写进数据库文件，之后还能查询出来。三个对象协同工作：

| 对象 | 角色 | 在 AIPowerDict 中的位置 |
|---|---|---|
| `@Model` 类 | schema：字段与关系 | `Models/` |
| `ModelContainer` | 数据库本身：文件位置、iCloud 同步 | 在 `App/AIPowerDictApp.swift` 中创建一次 |
| `ModelContext` | 一次工作会话：查询、插入、删除、保存 | 通过 `@Environment(\.modelContext)` 送达 |

一个典型项目里有两种模型，这里两种都有：

- **持久化模型**（`@Model`）：存在设备上。如 `Word`、`ReviewRecord`。
- **传输模型**（`Codable` 结构体）：一份 JSON（JavaScript Object Notation，JavaScript 对象表示法）回复的形状，解码后即丢弃。如 `Models/` 里的 `TrendingWord`，以及在 `Services/AIService.swift` 中、紧挨着解码代码声明的 `WordCore`、`WordExplanation`。

### Services：动词

```
Services/
├── AIService.swift               调用后端
├── RequestSigner.swift           给每个请求签名
├── CertificatePinner.swift       只接受预期的服务器证书
├── AIPrompts.swift               提示词文本
├── Config.swift                  读取 config.plist
├── OCRService.swift              从图片中提取文字（Vision 框架）
├── SpeechService.swift           语音转文字
├── TextToSpeechService.swift     TTS 发音
├── MembershipService.swift       内购（StoreKit）
├── UsageTracker.swift            每日免费额度
├── ReferralService.swift         邀请码
├── StreakService.swift           连续打卡天数
├── SpacedRepetitionService.swift 复习排期算法
├── LanguageManager.swift         应用内语言切换
├── AnalyticsService.swift        事件埋点
└── PerformanceMeasurer.swift     计时
```

一个服务把**一种能力**包在一个小巧的 Swift 接口后面，让应用的其余部分不必操心它的细节。（上面的 TTS 即 Text To Speech，文本转语音。）这十六个文件可以归为四个家族：

| 家族 | 成员 | 包装的是什么 |
|---|---|---|
| 后端 | `AIService`、`RequestSigner`、`CertificatePinner`、`AIPrompts`、`Config` | HTTPS（Hypertext Transfer Protocol Secure，安全超文本传输协议）与服务器的 API（Application Programming Interface，应用程序编程接口） |
| 设备 | `OCRService`、`SpeechService`、`TextToSpeechService` | 系统框架：Vision、Speech、AVFoundation |
| 业务规则 | `MembershipService`、`UsageTracker`、`ReferralService`、`StreakService`、`SpacedRepetitionService`、`LanguageManager` | 多个界面共享的规则和状态 |
| 可观测性 | `AnalyticsService`、`PerformanceMeasurer` | 第三方 SDK（Software Development Kit，软件开发工具包） |

服务有两种生命周期。**全应用级、有状态的**（`UsageTracker`、`MembershipService`）是 `@Observable` 类，在 `App/` 里创建一次并通过 environment 注入，因为好几个界面必须看到同一份额度。**无状态的**（`AIService`、`AnalyticsService`）则在需要的地方创建，或者通过静态函数使用。

它和 view model 的区别在于：view model 持有的是**某一个界面**的状态；服务持有的是**任何界面**都可能用到的一种能力。

```swift
// Services/AIService.swift
actor AIService {
    private let session: URLSession   // configured with CertificatePinner as delegate

    func fetchWordCore(_ word: String, context: String? = nil)
        async throws -> TimedResult<WordCore> { … }
}
```

`actor` 意味着来自不同任务的调用会被自动串行化，所以并发的查询不会把共享状态弄乱。

可观测性家族展示了一个值得照搬的模式：在功能层面，`AnalyticsService` 是唯一导入 `TelemetryDeck` 的文件，其他所有文件都调用 `AnalyticsService.wordSearched(…)`。哪天要换统计服务商，只需改这一个文件。

### Extensions：形容词

```
Extensions/
├── String+Extensions.swift
├── Color+Extensions.swift     例如 Color(hex: "#007AFF")
├── Date+Extensions.swift
└── KeychainHelper.swift       在钥匙串中读写密钥
```

Swift 的 `extension` 可以给不归你所有的类型添加方法。`Type+Something.swift` 的命名是一种约定。这个文件夹就是个工具抽屉：小巧、无状态、可以从任何一层调用的辅助代码。（`KeychainHelper` 在语言意义上并不是 extension，它只是作为辅助工具住在这里。）正如 [02 · 是什么](../02-what.md) 中提到的，这和 *app extension*（应用扩展）毫无关系。

## 交互关系

*在底层，谁调用谁？*

```mermaid
flowchart LR
    VM["ViewModel"] -->|"canLookup?"| UT["UsageTracker"]
    VM -->|"fetchWordCore"| AI["AIService"]
    AI --> RS["RequestSigner"]
    AI --> CFG["Config"]
    CFG -->|"读取"| CP[("config.plist")]
    AI -->|"HTTPS"| BE[("后端")]
    AI -->|"Codable 结构体"| VM
    VM -->|"插入 / 查询"| MC["ModelContext"]
    MC --> DB[("SQLite 文件")]
    MC -.->|"同步"| IC[("iCloud")]
    VM -->|"wordSearched"| AN["AnalyticsService"]
    AN --> TD["TelemetryDeck 包"]
```

## ⚓ 回到示例

**R4.** view model 向数据库查询有没有缓存条目：

```swift
let descriptor = FetchDescriptor<Word>(predicate: #Predicate { $0.text == cleanedText })
if let cached = try? modelContext.fetch(descriptor).first, !cached.definitions.isEmpty {
    currentWord = cached          // cache hit: no network, no quota cost
    …
    return
}
guard usage.canLookup(isPremium: membership.isPremium) else {
    showPaywall = true            // quota exhausted
    return
}
usage.recordLookup()
```

`Word` 模型决定了能查询什么；`UsageTracker` 则掌管「每天能免费查几次」这条规则。

**R5.** 缓存未命中时，`AIService` 为「serendipity」构造一个请求。`Config` 从 `config.plist` 提供后端 URL（Uniform Resource Locator，统一资源定位符）。`RequestSigner` 添加用 HMAC-SHA256（Hash-based Message Authentication Code + Secure Hash Algorithm 256，一种带密钥的哈希）算出的签名请求头。`URLSession` 把请求发出去，而除非服务器出示预期的证书，`CertificatePinner` 会拒绝这次连接。JSON 回复被解码成 `WordCore` 及相关结构体。多个请求并行发出，这样发音会比冗长的词源先到。

**R6.** view model 把解码出的字段复制进一个 `Word`，然后调用 `modelContext.insert(word)`。SwiftData 把它写进本地数据库；在真机上还会镜像到私有 iCloud 数据库，这是 [05.2](02-info-plist-and-entitlements.md) 里的 entitlement 所允许的。同时还会插入一条 `SearchHistory` 记录，`LookupView` 上的最近搜索列表通过 `@Query` 自动更新。

**R7.** `AnalyticsService.wordSearched(source: .text, cacheHit: false)` 通过 TelemetryDeck 包发出一个事件。

## 故障表现

| 症状 | 原因，以及设计如何应对 |
|---|---|
| 没有网络 | `AIService` 抛出错误；view model 捕获后设置 `errorMessage`；视图显示重试页。已缓存的单词照样能打开。 |
| 后端返回了意料之外的 JSON | 解码在服务边界处就抛出错误，畸形数据永远到不了模型或视图。 |
| 重命名某个模型属性后崩溃 | 已存储的数据与定义对不上了。正因如此，`Word.swift` 里有一条警告注释：永远不要复用旧的属性名。修改持久化模型需要一套迁移方案。 |
| 额度被重置，或者重复计数 | 规则只住在一个地方（`UsageTracker`），所以只需修一个地方。 |
| 某个服务需要用到视图 | 依赖箭头指反了。服务应该返回数据或抛出错误，由 view model 决定显示什么。 |

---
← [05.5 · Views 与 ViewModels](05-views-and-viewmodels.md) · 下一篇 → [5.7 · 包依赖（英文）](../../05-deep-dives/07-package-dependencies.md) · 返回[概念地图](../03-concept-map.md)
