# 05.1 · Project、Target 与 Scheme：决定构建什么、怎么构建

> 英文原文：[5.1 — Project, Targets and Schemes](../../05-deep-dives/01-project-targets-and-schemes.md)
>
> **你在哪里：**第一篇深入专题，对应导航器最顶端那个蓝色图标。
> **读完本篇你会知道：**`.xcodeproj` 里装了什么，target 的各个构建阶段如何处理不同类型的文件，构建设置和配置是怎样一层层叠加的，以及 scheme 在此之上又补充了什么。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| ID | Identifier | 标识符 |
| IAP | In-App Purchase | 应用内购买 |
| SPM | Swift Package Manager | Swift 包管理器 |
| CI | Continuous Integration | 持续集成 |

## 角色回顾

**负责：**构建什么、用哪些文件、带什么设置。**对应示例步骤：**B1、B3（同时指挥 B2 和 B4–B6）。

## 内部设计

### 磁盘上有什么

```
AIPowerDict.xcodeproj/                  ← 一个文件夹，Finder 把它显示成单个文件
├── project.pbxproj                     ← 项目本体：文件、target、设置
├── project.xcworkspace/
│   └── xcshareddata/swiftpm/Package.resolved   ← 包的锁定文件（见 5.7）
├── xcshareddata/xcschemes/AIPowerDict.xcscheme ← 共享 scheme，提交到 Git
└── xcuserdata/                         ← 每个用户自己的界面状态，不提交
```

`project.pbxproj` 是一个文本文件，里面是一个个用 24 位十六进制 ID（Identifier，标识符）标记的对象。你几乎不会去读它，但知道它的存在，就能理解新手最常踩的那个坑（见「故障表现」）。

### Target 与它的构建阶段

AIPowerDict 有两个 target：

| Target | 产物类型 | 产物 |
|---|---|---|
| `AIPowerDict` | 应用（application） | `AIPowerDict.app` |
| `AIPowerDictUITests` | UI 测试包（UI testing bundle） | `AIPowerDictUITests.xctest` |

一个 target 主要就是一串**构建阶段（build phase）**。应用 target 有三个阶段，导航器里的每一类文件都恰好归入其中一个：

| 构建阶段 | 接收 | 产出 | 对应导航器里的 |
|---|---|---|---|
| **Compile Sources**（编译源码） | `.swift` 文件 | 一个模块、一个可执行文件 | `App`、`Views`、`ViewModels`、`Models`、`Services`、`Extensions` 下的全部内容 |
| **Link Binary With Libraries**（链接库，即 Frameworks） | 包产物、系统框架 | 链接完成的可执行文件 | `Sentry`、`TelemetryDeck` |
| **Copy Bundle Resources**（复制包资源） | 其余所有属于该 target 的文件 | `.app` 里的文件 | `Assets.xcassets`、`Localizable.strings`、`config.plist`、`PrivacyInfo.xcprivacy` |

`Info.plist` 和 `.entitlements` 文件**不属于任何阶段**。它们由构建设置（`INFOPLIST_FILE`、`CODE_SIGN_ENTITLEMENTS`）点名，交给专门的步骤处理。如果再把 `Info.plist` 放进 Copy Bundle Resources，就会得到经典的「Multiple commands produce Info.plist」错误。

一个文件是否属于某个 target，叫作 **target 成员资格（target membership）**，可以在 Xcode 右侧边栏的 File inspector（文件检查器）里看到。

### 层层叠加的构建设置

构建设置就是一个有名字的值。一次构建最终用到的值来自多个层级，后面的层覆盖前面的层：

```mermaid
flowchart LR
    D["Xcode 默认值"] --> P["项目级"] --> T["Target 级"] --> C["配置<br/>（Debug / Release）"] --> F["最终值"]
```

*一个构建设置是怎样得到最终值的？*

AIPowerDict 里值得认得的几个：

| 设置 | 值 | 作用 |
|---|---|---|
| `PRODUCT_BUNDLE_IDENTIFIER` | `com.geekchow.AIPowerDict`（前缀 + target 名） | 应用的唯一 ID，会被代入 `Info.plist` |
| `MARKETING_VERSION` | `1.0.4` | 用户看到的版本号 |
| `CURRENT_PROJECT_VERSION` | `11` | 构建号 |
| `SWIFT_VERSION` | `6.2` | 语言模式 |
| `IPHONEOS_DEPLOYMENT_TARGET` | `18.0` | 应用能运行的最低 iOS 版本 |
| `ASSETCATALOG_COMPILER_APPICON_NAME` | `AppIcon` | 素材目录里哪一组图标作为应用图标 |
| `CODE_SIGN_STYLE` | `Automatic` | 由 Xcode 管理证书和描述文件 |

### Scheme

scheme 回答的是：「我按下这个按钮，会发生什么？」它为每个动作各写一条：

| 动作 | AIPowerDict 的 scheme 规定 |
|---|---|
| Build | 构建 `AIPowerDict`（Test 动作还会构建测试） |
| Run | 使用 Debug 配置，启动 `AIPowerDict.app`，并以 `StoreKit.storekit` 作为本地购买配置 |
| Test | 运行 `AIPowerDictUITests` |
| Profile / Archive | 使用 Release 配置 |

启动参数、环境变量和模拟定位也都放在 scheme 里。正是那条 `StoreKit.storekit` 配置，让 IAP（In-App Purchase，应用内购买）商品不连 App Store 也能在模拟器里出现。

### 分组、文件夹，以及生成器

早年导航器里的文件夹是**分组（group）**：纯粹是视觉上的，你在磁盘上加了文件，除非再手动添加引用，否则什么都不会发生。从 Xcode 16 起，新项目改用**与磁盘同步的文件夹**，文件夹里的每个文件都会自动加入 target。AIPowerDict 走的是第三条路：它的项目由 XcodeGen 根据 `project.yml` 生成，XcodeGen 扫描 `AIPowerDict/` 目录，替你写好所有引用：

```yaml
targets:
  AIPowerDict:
    type: application
    platform: iOS
    sources:
      - AIPowerDict          # scan this folder; .swift → compile, others → resources
    dependencies:
      - package: TelemetryDeck
      - package: Sentry
```

十二行配置，顶替了 `project.pbxproj` 里的好几百行。

## 交互关系

- **→ 包依赖（5.7）：**项目里列出包的 URL 和版本规则，由 SPM（Swift Package Manager，Swift 包管理器）负责解析。
- **→ Info.plist 与 entitlements（5.2）：**构建设置指向这两个文件，并为其中的 `$(…)` 占位符提供取值。
- **→ 产物（5.8）：**每个 target 的输出都出现在那里。

## ⚓ 回到示例

**B1.** 按下 Run 时，Xcode 查阅 `AIPowerDict.xcscheme`：Run 动作 → Debug → target `AIPowerDict`。

**B3.** Compile Sources 阶段把所有属于该 target 的 `.swift` 文件*一起*交给编译器。这就是为什么 `Views/Lookup/` 里的 `LookupView.swift` 不用任何 `import` 就能直接使用 `ViewModels/` 里的 `WordLookupViewModel`：对编译器来说，文件夹边界根本不存在。在构建日志里，这体现为一组 `SwiftCompile`，后面跟着一行 `Ld`（链接），其中也点名了 Sentry 和 TelemetryDeck。

不开 Xcode 窗口，也能重现 B1–B6：

```bash
xcodebuild -project AIPowerDict.xcodeproj -scheme AIPowerDict \
           -configuration Debug -destination 'generic/platform=iOS Simulator' build
```

同一个项目、同一个 scheme，结果完全相同。CI（Continuous Integration，持续集成）跑的就是这条命令。

## 故障表现

| 症状 | 原因 |
|---|---|
| 「Cannot find 'Foo' in scope」，可 `Foo.swift` 明明就在那里 | 文件在磁盘上，却不是该 target 的成员。 |
| 图片或 `.plist` 在运行时加载出来是 `nil` | 资源不在 Copy Bundle Resources 里。 |
| 「Multiple commands produce …」 | 同一个文件出现在两个阶段里，或者扁平的应用包里有两个同名文件。 |
| `project.pbxproj` 出现合并冲突 | 两个人都添加了文件。生成器和与磁盘同步的文件夹要消除的正是这种痛苦。 |
| Debug 下正常，Release 下出错 | 两种配置之间某个设置或 `#if DEBUG` 分支不一样。 |

---
← [04 · 贯穿示例](../04-running-example.md) · 下一篇 → [05.2 · Info.plist 与 Entitlements](02-info-plist-and-entitlements.md) · 返回[概念地图](../03-concept-map.md)
