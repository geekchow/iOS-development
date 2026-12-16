# 03 · 概念地图：六个核心概念与八个关键角色

> 英文原文：[3 — The Concept Map](../03-concept-map.md)
>
> **你在哪里：**第三阶段。用一个较浅的层次，把整片地形一次看全。
> **读完本篇你会知道：**六个核心概念；八个关键角色，以及它们各自管什么；还有一张它们如何协作的图。暂不涉及内部细节。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| CI | Continuous Integration | 持续集成 |
| MVVM | Model–View–ViewModel | 模型–视图–视图模型 |
| API | Application Programming Interface | 应用程序编程接口 |
| UI | User Interface | 用户界面 |
| URL | Uniform Resource Locator | 统一资源定位符 |

## 3.1 从问题到概念

下表按依赖顺序排列：每个概念只用到排在它上面的那些。

| 现实中的需求 | 概念 | 为什么要这层抽象 |
|---|---|---|
| 「用一个地方描述我们要构建的一切」 | **项目（Project）** | 一个文件（`.xcodeproj`），编辑器、构建系统和 CI（Continuous Integration，持续集成）都读它。 |
| 「这组文件变成那一个东西」 | **目标（Target）** | 一份配方，一个产物。让应用和它的测试放在一起，却分开构建。 |
| 「具体怎么构建」 | **构建设置与构建阶段** | 设置是一个个具名的值（Swift 版本、bundle identifier、签名团队）；阶段是有序的步骤（编译源码、链接、复制资源）。 |
| 「按下 Run、Test 或 Archive 时发生什么」 | **方案（Scheme）** | 选定构建哪些 target、用哪套配置（Debug 或 Release），以及启动什么。 |
| 「iOS 安装和启动的那个东西」 | **应用包（App bundle）** | 一个以 `.app` 结尾、布局固定的文件夹：可执行文件、`Info.plist`、资源、签名。 |
| 「让 9000 行代码依然好找」 | **MVVM 分层** | MVVM（Model–View–ViewModel，模型–视图–视图模型）按「修改的理由」拆分代码：数据、绘制、决策，外加负责对接外部世界的 Services。 |

后面还会遇到几个派生概念，都由上面这些拼成：*配置*（configuration，一组具名的构建设置，比如 Debug）、*模块*（module，一个 target 的 Swift 代码编译出的东西）、*能力*（capability，一项 entitlement 加上 Apple 那边对应的设置）、*本地化*（localisation，按语言划分的资源文件夹）。

## 3.2 关键角色

第五阶段会按下面的顺序，给每个关键角色一篇深入解析。

| # | 关键角色 | 在导航器里 | 负责 | 知道什么 | 不做什么 |
|---|---|---|---|---|---|
| 1 | **Project、targets、schemes** | 蓝色的 `AIPowerDict` 根节点 | 构建什么、用哪些文件、按什么设置 | 每个文件属于哪个 target、构建设置、包列表 | 不承载任何应用行为。删掉一个文件引用改变的是构建，而不是文件本身。 |
| 2 | **Info.plist 与 entitlements** | `Info.plist`、`AIPowerDict.entitlements` | 应用向系统做出的声明 | bundle identifier、版本号、权限说明文案、URL scheme；iCloud 与推送权限 | 自己什么都授予不了。说了算的是描述文件（provisioning profile）和用户的同意。 |
| 3 | **素材与资源** | `Assets.xcassets`、`Resources/` | 包里一切不是代码的东西 | 图标、颜色、翻译字符串、运行时配置、隐私清单 | 不含逻辑。代码在运行时按名字去查找它们。 |
| 4 | **应用入口** | `App/` | 执行流进入你代码的地方，以及共享对象的装配 | 哪些服务贯穿应用整个生命周期、根视图、数据库容器 | 不实现功能。它负责组装，干活的是别人。 |
| 5 | **Views 与 ViewModels** | `Views/`、`ViewModels/` | 一个页面的外观（View）及其状态与决策（ViewModel） | View 知道布局；ViewModel 知道加载标志、当前单词、错误 | View 不调网络；ViewModel 不管布局。 |
| 6 | **Models、Services、Extensions** | `Models/`、`Services/`、`Extensions/` | 数据的形状；对网络、语音、内购、数据分析的访问；小工具函数 | Model 知道字段和关系；Service 知道接口地址和系统 API（Application Programming Interface，应用程序编程接口） | Model 不自己去取数据；Service 不保存页面状态。 |
| 7 | **包依赖** | `Package Dependencies` | 锁定版本的第三方代码 | 仓库 URL（Uniform Resource Locator，统一资源定位符）、版本规则、解析出的版本 | 不住在你的仓库里。仓库里只有引用和锁文件。 |
| 8 | **产物与测试** | `Products`、`AIPowerDictUITests` | 构建输出，以及一个从外部驱动应用的第二个 target | 构建出的 `.app` 在哪；测试步骤与预期 | Products 不可编辑。UI（User Interface，用户界面）测试看不到应用内部的对象。 |

### 文件夹如何分层

*哪个文件夹可以依赖哪个？*

```mermaid
flowchart TB
    APP["App/<br/>入口与装配"] --> V["Views/<br/>用户看到的"]
    APP --> SVC
    V --> VM["ViewModels/<br/>状态与决策"]
    VM --> SVC["Services/<br/>网络、语音、内购"]
    VM --> M["Models/<br/>数据形状"]
    SVC --> M
    V -.读取.-> M
    EXT["Extensions/<br/>String、Date、Color<br/>上的小工具"] -.被所有层使用.-> V
    PKG["包：<br/>Sentry、TelemetryDeck"] --> SVC
    PKG --> APP
```

箭头从使用者指向被使用者。让分层真正有用的规则是：**箭头只往下走。**Service 从不引用 View，Model 从不调用 Service。

## 3.3 协作一览

各角色协作的时刻有两个：**构建时**，输入变成一个包；**运行时**，包里的内容开始发挥作用。

*导航器里的条目如何变成一个应用？运行起来后又各自做什么？*

```mermaid
flowchart LR
    subgraph Inputs["输入（导航器中）"]
        SRC["App、Views、<br/>ViewModels、Models、<br/>Services、Extensions<br/>里的 Swift 文件"]
        PK["Package Dependencies"]
        AS["Assets.xcassets"]
        RS["Resources/"]
        IP["Info.plist"]
        EN[".entitlements"]
    end
    subgraph Build["构建（由项目 + scheme 决定）"]
        C["编译 + 链接"]
        A["编译素材"]
        CP["复制"]
        PR["处理"]
        SG["代码签名"]
    end
    subgraph Bundle["AIPowerDict.app"]
        EXE["AIPowerDict<br/>（可执行文件）"]
        FW["Frameworks/"]
        CAR["Assets.car + 图标"]
        LP["*.lproj、config.plist"]
        IP2["Info.plist"]
        SIG["_CodeSignature +<br/>内嵌 entitlements"]
    end
    SRC --> C --> EXE
    PK --> C
    PK --> FW
    AS --> A --> CAR
    RS --> CP --> LP
    IP --> PR --> IP2
    EN --> SG --> SIG
```

到了运行时，方向反过来：iOS 先读取 `Info.plist` 和签名，再启动可执行文件；其中的代码从 `Assets.car` 取颜色，从各个 `.lproj` 文件夹取字符串，从 `config.plist` 取配置。

有两条边缘路径要记住，深入解析篇里都会追踪：

- **文件在磁盘上，却不在 target 里。**它哪儿都不会被编译，应用表现得就像它不存在一样（[5.1（英文）](../05-deep-dives/01-project-targets-and-schemes.md)）。
- **代码索要了声明里没有提前说明的东西。**在 `Info.plist` 里没写使用说明就调用相机，应用会被直接终止（[5.2（英文）](../05-deep-dives/02-info-plist-and-entitlements.md)）。

---
下一篇 → [04 · 贯穿示例（英文）](../04-running-example.md) · 返回[系列导读](00-overview.md)
