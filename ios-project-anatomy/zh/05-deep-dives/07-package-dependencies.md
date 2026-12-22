# 05.7 · Package Dependencies：第三方代码如何进入应用

> 英文原文：[5.7 — Package Dependencies](../../05-deep-dives/07-package-dependencies.md)
>
> **你在哪里：**第七篇深入专题，对应导航器最底部的那一栏。
> **读完本篇你会知道：**第三方代码是怎样被声明、锁定版本、编译，并最终送进应用里的。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| SPM | Swift Package Manager | Swift 包管理器 |
| CI | Continuous Integration | 持续集成 |
| API | Application Programming Interface | 应用程序编程接口 |
| SDK | Software Development Kit | 软件开发工具包 |

## 角色回顾

**负责：**版本确定的外部代码。**对应示例步骤：**B2、B3、R1、R7。

## 内部设计

AIPowerDict 用了两个包：

| 包 | 用途 | 声明的规则 | 实际解析出的版本 |
|---|---|---|---|
| **Sentry** | 崩溃与错误上报 | 从 8.49.0 起 | 8.58.0 |
| **TelemetryDeck** | 注重隐私的使用数据统计 | 从 2.5.0 起 | 2.11.0 |

两者都通过 **SPM**（Swift Package Manager，Swift 包管理器）引入，它内置在 Xcode 里。所谓「包」，就是一个根目录下放着 `Package.swift` 清单文件的 Git 仓库。

### 规则与解析结果

每个依赖都有两份信息，分别存放在两个地方：

| | 存放位置 | 表达的意思 | 例子 |
|---|---|---|---|
| **版本规则** | `project.pbxproj`（由 `project.yml` 生成） | 你愿意接受什么 | 「8.49.0 及以上，低于 9.0.0」 |
| **解析出的版本** | `AIPowerDict.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` | 你实际拿到了什么 | 8.58.0，附带精确的提交哈希 |

`Package.resolved` 是一个**锁文件**。务必把它提交进仓库，这样每位开发者和 CI（Continuous Integration，持续集成）机器编译的都是同一份代码。导航器里包名旁边显示的版本号，就是从这个文件读出来的。

「从 8.49.0 起」依赖的是**语义化版本**约定：在主版本 8 之内，更新不应破坏已有的 API（Application Programming Interface，应用程序编程接口）用法，所以 SPM 可以挑选任何不低于 8.49.0 的 8.x 版本。

### 包、产品与 Target

一个包可以对外提供多个**产品**（product，也就是库）。Target 按需链接自己想要的产品：

```yaml
# project.yml
packages:
  Sentry:
    url: https://github.com/getsentry/sentry-cocoa
    from: 8.49.0
targets:
  AIPowerDict:
    dependencies:
      - package: Sentry
        product: Sentry
```

光把包加进工程还不够。产品还必须出现在 target 的 **Link Binary With Libraries** 构建阶段里（见 [05.1](01-project-targets-and-schemes.md)），否则 `import Sentry` 会失败。

### 代码如何进入应用

*包里的代码要经过哪条路径才能进入应用包？*

```mermaid
flowchart LR
    R["版本规则<br/>（工程文件）"] --> RES["解析"]
    L["Package.resolved<br/>（锁文件）"] --> RES
    RES --> F["拉取到<br/>DerivedData/SourcePackages"]
    F --> B["编译包源码<br/>或使用预编译二进制"]
    B -->|"静态"| EXE["并入<br/>应用可执行文件"]
    B -->|"动态"| FW["AIPowerDict.app/<br/>Frameworks/"]
    B -->|"包资源"| RB["AIPowerDict.app/<br/>*.bundle"]
```

这两个包恰好展示了两种交付方式。打开编译好的应用包看一眼：

```
AIPowerDict.app/
├── AIPowerDict                           ← 可执行文件；TelemetryDeck 的代码就在里面
├── Frameworks/Sentry.framework           ← Sentry 以动态 framework 形式交付
└── TelemetryDeck_TelemetryDeck.bundle    ← TelemetryDeck 自带的资源
```

- **静态链接**把库的代码直接复制进你的可执行文件。启动时不需要额外加载任何东西。
- **动态链接**把库保留为 `Frameworks/` 下一个独立的 `.framework`，在应用启动时加载，并随应用一起签名。

选哪种由包的作者决定。只有在检查应用包内容或测量启动耗时的时候，你才会察觉到差别。

包的源码被下载到 Xcode 的 `DerivedData` 文件夹里，**而不是你的仓库中**。导航器里展示的包源码是只读的。

## 交互关系

- **← Project（05.1）：**保存版本规则和链接阶段的条目。
- **→ App（05.4）、Services（05.6）：**仅有的导入方。Sentry 和 TelemetryDeck 在 `AIPowerDictApp.init()` 里启动；事件统一经由 `AnalyticsService` 发出。
- **→ Resources（05.3）：**每个 SDK（Software Development Kit，软件开发工具包）都自带隐私清单，App Store 会把它们和你自己的隐私清单合并。
- **→ Signing（05.2）：**内嵌的 framework 在 B6 步骤中用应用的签名身份一并签名。

## ⚓ 回到示例

**B2.** 在一份全新克隆的代码上，Xcode 显示「Resolving Package Graph」，读取 `Package.resolved`，拉取 Sentry 8.58.0 和 TelemetryDeck 2.11.0，并赶在应用自己的源码之前把它们编译好。

**B3.** 链接步骤把 TelemetryDeck 合并进可执行文件，同时记录下对 `Sentry.framework` 的加载时引用；后面的某个步骤会把这个 framework 复制进 `Frameworks/`。

**R1.** `SentrySDK.start { … }` 和 `TelemetryDeck.initialize(config:)` 在 `AIPowerDictApp.init()` 中执行。从此刻起，查询「serendipity」过程中任何位置发生的崩溃都会被上报。

**R7.** `AnalyticsService.wordSearched(…)` 把调用转发给 TelemetryDeck 的 signal API。

## 故障表现

| 症状 | 原因 |
|---|---|
| 「No such module 'Sentry'」 | 产品没有链接到当前 target，或者包解析失败。 |
| 「Package resolution failed」，或者不同机器编译结果不一致 | `Package.resolved` 缺失或没有提交。*File › Packages › Reset Package Caches* 可以清掉损坏的缓存。 |
| 启动即崩溃：「Library not loaded: @rpath/Sentry.framework」 | 动态 framework 链接了，却没有嵌入应用包。 |
| 一次主版本升级把编译搞挂了 | 意料之中：新的主版本可能改动 API。「从……起」规则之所以能保护你，正是因为它不会自动跨过主版本。 |
| 应用体积或启动耗时变大 | 每个依赖都有成本。添加之前先测量。 |

---
← [05.6 · Models、Services 与 Extensions](06-models-services-extensions.md) · 下一篇 → [5.8 · 产物与测试（英文）](../../05-deep-dives/08-products-and-tests.md) · 返回[概念地图](../03-concept-map.md)
