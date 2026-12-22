# 05.8 · Products 与 Tests：构建产物与 UI 测试

> 英文原文：[5.8 — Products and Tests](../../05-deep-dives/08-products-and-tests.md)
>
> **你在哪里：**最后一篇深入专题。讲构建的产出物，以及负责检验前者的第二个 target。
> **读完本篇你会知道：**`Products` 分组里显示的是什么、`.app` 里面装了什么，以及 UI 测试 target 与应用之间是什么关系。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| UI | User Interface | 用户界面 |
| IPA | iOS App Store Package | iOS 应用商店安装包 |
| SDK | Software Development Kit | 软件开发工具包 |

## 角色回顾

**Products 不拥有**任何东西，它们只是指向构建产物的引用。**UI 测试 target 负责**从外部驱动应用的自动化检查。**对应示例步骤：**B6、T1。

## 内部设计

### Products 分组

```
Products
├── AIPowerDict.app
└── AIPowerDictUITests.xctest
```

每个 target 对应一项。它们**不是你仓库里的文件**，而是指向 Xcode 的构建目录：

```
~/Library/Developer/Xcode/DerivedData/AIPowerDict-<hash>/Build/Products/Debug-iphonesimulator/
```

目录名由构建配置和平台拼成，所以 Debug 模拟器构建和 Release 真机构建永远不会互相覆盖。某个产物还没构建过时，对应条目会显示为灰色或红色，比如截图里的 `AIPowerDictUITests.xctest`。右键 › *Show in Finder* 就能打开真正的文件。

### 应用包里有什么

`AIPowerDict.app` 其实是一个文件夹。下面是一次 Release 构建的完整顶层内容，以及每一项的来源：

| 应用包中的内容 | 来源 | 详见 |
|---|---|---|
| `AIPowerDict`（可执行文件） | `App`、`Views`、`ViewModels`、`Models`、`Services`、`Extensions` 中的所有 Swift 文件，外加静态链接的包 | 05.1、05.4–05.7 |
| `Info.plist` | `Info.plist`，占位符已展开 | 05.2 |
| `Assets.car`、`AppIcon*.png` | `Assets.xcassets` | 05.3 |
| `en.lproj/`、`zh-Hans.lproj/`、`zh-Hant.lproj/` | `Resources/*.lproj` | 05.3 |
| `config.plist`、`PrivacyInfo.xcprivacy`、`StoreKit.storekit` | `Resources/` | 05.3 |
| `Frameworks/Sentry.framework` | Sentry 包 | 05.7 |
| `TelemetryDeck_TelemetryDeck.bundle` | TelemetryDeck 包的资源 | 05.7 |
| `_CodeSignature/` | 代码签名；封存上面的每一个文件，并携带 entitlements | 05.2 |
| `embedded.mobileprovision` | 描述文件（provisioning profile，仅真机构建才有） | 代码签名系列 |
| `PkgInfo` | 历史遗留的类型标记 | — |

「这些文件夹是怎样组成一个应用的」，答案就在这张表里：**六个代码文件夹变成一个文件；其余的东西或复制、或编译到它旁边；最后用一个签名把全部内容封存起来。**

要分发时，*Product › Archive* 会以 Release 配置构建，并把 `.app` 包进一个 `.xcarchive`；再从中导出，就得到 IPA（iOS App Store Package，iOS 应用商店安装包）。IPA 本质上是应用包的一个 zip 压缩包，TestFlight 和 App Store 接收的就是它。

### UI 测试 target

```
AIPowerDictUITests/
├── LanguageUITests.swift
├── LanguageScreenshotTests.swift
├── PronunciationScreenshotTests.swift
├── ReviewFlashCardScreenshotTests.swift
└── …（共 9 个文件）
```

Xcode 提供两类测试 target：

| | 单元测试 | UI 测试 |
|---|---|---|
| 运行位置 | 在应用进程内部（或者根本不需要应用） | 在一个**独立进程**里 |
| 能看到什么 | 应用的类型和函数，通过 `@testable import` | 只有屏幕上显示的东西，借助无障碍系统读取 |
| 适合测什么 | view model、服务、算法 | 完整流程、本地化、截图 |
| 速度 | 快 | 慢 |

AIPowerDict 只有第二类，并把它用在两件事上：检查语言相关的行为，以及生成应用商店宣传截图。

*UI 测试是怎样够到应用的？*

```mermaid
sequenceDiagram
    participant R as 测试运行器进程<br/>（承载 AIPowerDictUITests.xctest）
    participant S as iOS
    participant A as AIPowerDict.app 进程

    R->>S: XCUIApplication().launch()<br/>携带 launchArguments
    S->>A: 用这些参数启动应用
    A->>A: App/ 读取参数，<br/>调整初始化流程
    R->>S: 查询：静态文本「查詞」存在吗？
    S->>A: 读取无障碍树
    A-->>S: 界面元素
    S-->>R: 存在
    R->>S: 点击、输入
    S->>A: 合成的触摸事件
```

由于测试无法直接伸手进应用内部，从测试到应用的唯一通道就是**启动参数**，而且应用必须主动配合。AIPowerDict 在 `App/AIPowerDictApp.swift` 里做了配合：

```swift
// UI screenshot tests inject "-seedReviewWord YES" to get an isolated in-memory store
let isUITest = UserDefaults.standard.bool(forKey: "seedReviewWord")
…
if CommandLine.arguments.contains("-uiTestScreenshotMode") {
    UIView.setAnimationsEnabled(false)
}
```

测试 target 依赖应用 target（`project.yml` 中的 `dependencies: - target: AIPowerDict`），所以每次跑测试都会先重新构建应用。它有自己的 bundle identifier 和一个自动生成的 `Info.plist`。

## 交互关系

- **← Project（05.1）：**scheme 的 Test 动作里列出了这个测试 target。
- **← App（05.4）：**响应启动参数。
- **← Resources（05.3）：**本地化测试断言的字符串来自各个 `.lproj` 文件。

## ⚓ 回到示例

**B6.** 签名完成，Products 下的 `AIPowerDict.app` 由灰变黑。Xcode 把这个文件夹安装进模拟器并启动它。验证一下构建出来的东西：

```bash
ls AIPowerDict.app                      # the table above
codesign -dv AIPowerDict.app            # identifier, team, signature details
```

**T1.** 按下 ⌘U，会运行包括下面这个在内的测试（已精简，并把启动辅助函数内联进来）：

```swift
// AIPowerDictUITests/LanguageUITests.swift
func testTraditionalChineseAutoDetected_zhTW() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(zh-TW)", "-AppleLocale", "zh_TW",
                           "-appLanguage", "system"]
    app.launch()

    XCTAssertTrue(app.staticTexts["設定"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["查詞"].exists)
}
```

这一个测试就贯穿了工程的大部分：scheme 构建两个 target；iOS 假装设备语言设成了繁体中文来启动应用包；`App/` 装配好各个服务；`LanguageManager` 选中 `zh-Hant.lproj`；`ContentView` 绘制出各个标签页；只有当 `Resources/zh-Hant.lproj/Localizable.strings` 里的字符串真的出现在屏幕上，测试才会通过。如果要为查词本身写 UI 测试，接下来会调用 `app.textFields.firstMatch.typeText("serendipity\n")`，然后等待详情页出现。

## 故障表现

| 症状 | 原因 |
|---|---|
| 改动在运行时没有生效 | 产物过期了。*Product › Clean Build Folder* 会删除构建产物，强制完整重新构建。 |
| UI 测试找不到某个元素 | 元素是靠可见文字定位的，而文字改了，或者随语言变了。在视图里设置稳定的 `accessibilityIdentifier` 就能解决。 |
| UI 测试单独跑能过，一起跑就失败 | 两次运行之间残留了状态。内存存储那个启动参数正是为此而设。 |
| 截图对比结果时好时坏 | 动画还没播完。`-uiTestScreenshotMode` 正是为此而设。 |
| 仅供测试的代码路径被打包进了正式应用 | 启动参数钩子会被编译进 Release 构建。要么让它们保持无害，要么用 `#if DEBUG` 包起来。 |

---
← [05.7 · Package Dependencies](07-package-dependencies.md) · 下一篇 → [06 · 完整演练（英文）](../../06-walkthrough.md) · 返回[概念地图](../03-concept-map.md)
