# 02 · Xcode 项目是什么，不是什么：定义、边界与周边生态

> 英文原文：[2 — What an Xcode Project Is (and Isn't)](../02-what.md)
>
> **你在哪里：**第二阶段。给出定义，并划清边界。
> **读完本篇你会知道：**「项目」和磁盘上那些文件夹有什么区别；项目不负责什么；以及它在周边工具中处于什么位置。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| SPM | Swift Package Manager | Swift 包管理器 |
| UI | User Interface | 用户界面 |
| YAML | YAML Ain't Markup Language | 一种配置文件格式 |
| IPA | iOS App Store Package | iOS 应用安装包（`.ipa` 文件） |
| HTTPS | HyperText Transfer Protocol Secure | 安全超文本传输协议 |

## 2.1 一句话定义

**Xcode 项目是一个描述文件（`AIPowerDict.xcodeproj`）：它把一组源码、资源和配置文件分组到若干 target 中，再给每个 target 配上构建设置和构建阶段，从而把这些文件变成一个或多个已签名的产物。**

导航器里的其他一切，要么是这份描述所点名的*输入*，要么是它的*输出*，要么是它拉进来的*依赖*。

## 2.2 导航器里的四类条目

| 类别 | AIPowerDict 中的条目 | 谁读它 | 能随便改名吗？ |
|---|---|---|---|
| **系统契约** | `Info.plist`、`AIPowerDict.entitlements`、`Assets.xcassets`、`Resources/*.lproj`、`Resources/PrivacyInfo.xcprivacy` | iOS、App Store、苹果的构建工具 | 文件名有时可以；里面的键和格式，绝对不行。 |
| **团队约定** | `App/`、`Views/`、`ViewModels/`、`Models/`、`Services/`、`Extensions/` | 只有人 | 可以。编译器根本不看文件夹名。 |
| **输出** | `Products/AIPowerDict.app`、`Products/AIPowerDictUITests.xctest` | 模拟器、真机、测试运行器 | 它们是生成出来的，不用你编辑。 |
| **外部代码** | `Package Dependencies/Sentry`、`Package Dependencies/TelemetryDeck` | 编译器和链接器 | 由 SPM（Swift Package Manager，Swift 包管理器）管理。 |

这张表是整个系列里最值得记住的一样东西。目录树里哪一项让你犯迷糊时，先问问它属于哪一行。

## 2.3 边界：项目不是什么

- **导航器不是文件系统。**侧边栏展示的是项目文件所*引用*的东西。`Products` 和 `Package Dependencies` 在你的仓库里根本不是文件夹。反过来，AIPowerDict 在磁盘上的根目录里还有 `project.yml`、`publish.sh` 和 `ExportOptions.plist`，导航器却不显示它们。
- **文件夹不是模块。**`Views` 没法对 `Services` 隐藏任何东西。一个 target 里的所有 Swift 文件编译成同一个模块，任何文件都能直接使用其他文件里任何非 `private` 的类型，连 `import` 都不用写。分层靠的是自律，不是强制。（真想强制，就得拆成独立的 target 或本地 Swift 包。）
- **项目不等于应用。**一个项目可以容纳很多 target：应用、小组件、手表应用、测试包。AIPowerDict 有两个。
- **这里的 `Extensions/` 不是指应用扩展。**在本项目里，这个文件夹放的是 Swift 的 `extension` 代码（`String+Extensions.swift` 之类）。*应用扩展*（小组件、分享面板、键盘扩展）是另一回事，它们会是独立的 target，各自带一份 `Info.plist`。
- **项目文件里不保存你的签名身份或任何机密。**它只写明一个团队和一种签名方式，证书和私钥都在钥匙串里。详见[代码签名系列](../../apple-code-signing-guide/zh/00-overview.md)。

## 2.4 在生态中的位置

*项目建立在什么之上？周围又有哪些东西？*

```mermaid
flowchart TB
    XG["XcodeGen：project.yml<br/>（可选的生成器）"] -->|生成| PROJ
    WS["工作区（.xcworkspace）<br/>把多个项目编为一组"] -.包含.-> PROJ
    PROJ["Xcode 项目<br/>（.xcodeproj）"] -->|被读取| BUILD["xcodebuild / Xcode<br/>构建系统"]
    SPM["Swift Package Manager<br/>（Package.resolved）"] -->|提供库| BUILD
    BUILD -->|调用| TOOLS["swiftc、ld、actool、<br/>codesign"]
    TOOLS --> APP["AIPowerDict.app<br/>（应用包）"]
    APP -->|归档 + 导出| IPA["用于 App Store /<br/>TestFlight 的 .ipa"]
```

- **在它下面：**命令行工具——编译器 `swiftc`、链接器 `ld`、素材目录编译器 `actool`，以及 `codesign`。项目决定运行其中哪些、处理哪些文件、带什么参数。
- **在它旁边：**SPM，负责解析并构建第三方包。较老的项目用 CocoaPods 或 Carthage 干同样的活。
- **在它上面：***工作区*（workspace）把多个项目编为一组。每个项目都自带一个很小的内置工作区（`.xcodeproj` 文件夹里的 `project.xcworkspace`），包的锁文件就放在那里。
- **生成器：**`project.pbxproj` 是机器写出来的文件，在 Git 里合并起来很痛苦。AIPowerDict 维护一份手写的小文件 `project.yml`（YAML，YAML Ain't Markup Language，一种配置文件格式），再用 **XcodeGen** 重新生成项目。Tuist 和 Bazel 是替代方案。这一步是可选的，大多数小项目直接在 Xcode 的 UI（User Interface，用户界面）里编辑项目。

## 2.5 最近的邻居，各一句话

| 邻居 | 区别在哪 |
|---|---|
| Swift 包（`Package.swift`） | 用代码描述库，没有面向应用的签名、`Info.plist` 或素材流水线。项目可以依赖包。 |
| Android Gradle 项目 | 角色相同。`build.gradle` ≈ target 的构建设置，`AndroidManifest.xml` ≈ `Info.plist` + entitlements，`res/` ≈ 素材目录 + 资源。 |
| Web 项目（`package.json` + 打包工具） | 角色相同，但产物不签名，也没有分量相当、由系统读取的清单文件。 |

## 2.6 小结

记住一句话：项目是一份「描述」，导航器是这份描述的视图，而不是磁盘的镜像。判断任何一个条目，先把它归进「系统契约、团队约定、输出、外部代码」四行中的一行，它该不该改、谁会读它，也就清楚了。

---
下一篇 → [03 · 概念地图](03-concept-map.md) · 返回[系列导读](00-overview.md)
