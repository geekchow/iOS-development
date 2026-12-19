# 05.3 · 资源与素材：应用包里除代码之外的一切

> 英文原文：[5.3 — Assets and Resources](../../05-deep-dives/03-assets-and-resources.md)
>
> **你在哪里：**第三篇深入专题。讲应用包里所有不是代码的东西。
> **读完本篇你会知道：**哪些东西放进 `Assets.xcassets`、哪些放进 `Resources/`，它们在构建时各自被怎样处理，以及代码在运行时怎样找到它们。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| plist | Property List | 属性列表 |
| JSON | JavaScript Object Notation | JavaScript 对象表示法 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| ID | Identifier | 标识符 |
| API | Application Programming Interface | 应用程序编程接口 |
| UI | User Interface | 用户界面 |
| IPA | iOS App Store Package | iOS 应用安装包 |

## 角色回顾

**负责：**图片、颜色、多语言文字、运行时配置，以及隐私清单。**对应示例步骤：**B4、R2。

## 内部设计

### 两种容器，两种待遇

| | `Assets.xcassets` | `Resources/` |
|---|---|---|
| 它是什么 | **资源目录**（asset catalog）：苹果规定的一种文件夹格式 | 普通文件夹，名字由团队自己定 |
| 构建时的处理 | 由 `actool` **编译**成一个二进制文件 `Assets.car` | 原样**复制** |
| 里面放 | 应用图标、图片、命名颜色、符号 | 字符串文件、plist（Property List，属性列表）、隐私清单，以及其他任何东西 |
| 怎么查找 | 按名字：`Color("AccentBlue")`、`Image("logo")` | 通过 `Bundle.main` 按文件名找，或走本地化 API（Application Programming Interface，应用程序编程接口） |

### 资源目录内部

```
Assets.xcassets/
├── AppIcon.appiconset/     ← 图标图片 + Contents.json
└── AccentBlue.colorset/    ← 含浅色与深色取值的 Contents.json
```

每个条目都是一个文件夹，里面的 `Contents.json`（JSON，JavaScript Object Notation，JavaScript 对象表示法）描述了若干**变体**：同一个名字，可以在浅色或深色模式、2x 或 3x 屏幕、iPhone 或 iPad 上解析成不同的数据。你只管要 `AccentBlue`，系统负责挑变体。这正是优先用资源目录、而不是散放图片文件的理由。

应用图标比较特殊：构建设置 `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` 告诉 `actool` 哪一组是图标。它还会额外输出 `AppIcon60x60@2x.png` 这样的散装文件，并把图标相关的键写进 `Info.plist`。

### Resources 内部

```
Resources/
├── en.lproj/        Localizable.strings   InfoPlist.strings
├── zh-Hans.lproj/   Localizable.strings   InfoPlist.strings
├── zh-Hant.lproj/   Localizable.strings
├── config.plist
├── PrivacyInfo.xcprivacy
└── StoreKit.storekit
```

| 文件 | 用途 | 谁来读 |
|---|---|---|
| `*.lproj/Localizable.strings` | 各语言的 UI（User Interface，用户界面）文字：`"tab.lookup" = "查词";` | 你的代码，按键查找 |
| `*.lproj/InfoPlist.strings` | `Info.plist` 里各项值的译文，例如应用名称和权限说明 | iOS |
| `config.plist` | 运行时设置：后端 URL（Uniform Resource Locator，统一资源定位符）、统计 ID（Identifier，标识符）、功能开关 | 你的代码，经由 `Services/Config.swift` |
| `PrivacyInfo.xcprivacy` | **隐私清单**：声明收集了哪些数据，以及使用某些 API 的理由 | App Store，审核时 |
| `StoreKit.storekit` | 本地定义的应用内购买商品，用于测试 | Xcode 的 scheme（见 [05.1](01-project-targets-and-schemes.md)） |

`.lproj` 文件夹（language project，语言工程）是系统约定的本地化方式：每种语言一个文件夹，里面的文件名都相同。运行时系统会挑出与用户语言设置最匹配的那个文件夹。

### 代码怎样找到一个资源

```swift
// Services/Config.swift — a file copied into the bundle, read by name
if let url = Bundle.main.url(forResource: "config", withExtension: "plist"),
   let dict = NSDictionary(contentsOf: url) { … }
```

`Bundle.main` 就是正在运行的应用的包文件夹。查找依据是**名字，而不是工程里的路径**：`.app` 里根本不存在 `Resources/` 这个文件夹。对比一下源码和产物：

| 在导航器里 | 在 `AIPowerDict.app` 里 |
|---|---|
| `Assets.xcassets/` | `Assets.car`、`AppIcon60x60@2x.png`、`AppIcon76x76@2x~ipad.png` |
| `Resources/en.lproj/Localizable.strings` | `en.lproj/Localizable.strings` |
| `Resources/config.plist` | `config.plist` |
| `Resources/PrivacyInfo.xcprivacy` | `PrivacyInfo.xcprivacy` |

除了 `.lproj` 文件夹，应用包是**扁平**的。两个来自不同源文件夹、但文件名相同的资源会互相冲突。

## 交互关系

```mermaid
flowchart LR
    P["Project（05.1）<br/>Copy Bundle Resources"] -->|决定是否打包| R["Assets.xcassets<br/>与 Resources/"]
    R -->|"InfoPlist.strings<br/>actool 图标键"| I["Info.plist（05.2）"]
    R -->|按名字查找<br/>编译器无法检查| V["Views 与 Services<br/>（05.5、05.6）"]
```

- **← Project（05.1）：**文件是否在 Copy Bundle Resources 里，决定了它会不会被打进包。
- **→ Info.plist（05.2）：**`InfoPlist.strings` 按语言覆盖 plist 里的值；`actool` 会补上图标相关的键。
- **→ Views 与 Services（05.5、05.6）：**它们按名字查找资源。两者之间的连接只是一个字符串，所以编译器帮不上忙。

## ⚓ 回到示例

**B4.** 构建日志里能看到一个 `CompileAssetCatalog` 步骤生成 `Assets.car`，`Resources/` 里每个文件对应一行 `CopyStringsFile` 或 `CpResource`。

**R2.** `ContentView` 给每个标签页定义一个键：

```swift
// App/ContentView.swift
case .lookup: "tab.lookup"
```

由字符串文件提供文字：

```
en.lproj/Localizable.strings        "tab.lookup" = "Lookup";
zh-Hans.lproj/Localizable.strings   "tab.lookup" = "查词";
zh-Hant.lproj/Localizable.strings   "tab.lookup" = "查詞";
```

AIPowerDict 通过自己的 `LanguageManager` 服务解析这个键（`lm.s("tab.lookup")`），这样用户可以在应用内切换语言，而不必跟随系统设置。没有这种需求的项目，直接用 SwiftUI 内置的查找方式 `Text("tab.lookup")` 即可。

**R5（预告）。**`AIService` 为查询「serendipity」所访问的后端地址，就是从 `config.plist` 里读出来的。

## 故障表现

| 症状 | 原因 |
|---|---|
| 界面上原样显示 `tab.lookup` | 该语言的字符串文件里缺这个键，或者文件没有加入 target。 |
| `Color("AccentBlu")` 什么也不显示，控制台有警告 | 名字拼错了。改用自动生成的符号（`Color(.accentBlue)`，Xcode 15 及以上），这类错误就会变成编译错误。 |
| 资源在你机器上能加载，干净构建后却加载不到 | 文件只加到了磁盘上，没有加进 Copy Bundle Resources。 |
| 已上架应用里的密钥被人提取 | **应用包里的一切，任何人解压 IPA（iOS App Store Package，iOS 应用安装包）都能读到。** plist 不是存放密钥的安全地方；把其中的值一律当作公开信息，安全校验放在服务端。 |
| 上传 App Store 因隐私原因被拒 | `PrivacyInfo.xcprivacy` 缺少某个需要说明理由的 API 声明。 |

---
← [05.2 · Info.plist 与 Entitlements](02-info-plist-and-entitlements.md) · 下一篇 → [05.4 · App 文件夹：程序入口与装配](04-app-entry-point.md) · 返回[概念地图](../03-concept-map.md)
