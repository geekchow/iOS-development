# 05.2 · Info.plist 与 Entitlements：应用如何向系统自我介绍

> 英文原文：[5.2 — Info.plist and Entitlements](../../05-deep-dives/02-info-plist-and-entitlements.md)
>
> **你在哪里：**第二篇深入专题。这两个文件不是写给编译器看的，而是写给系统看的。
> **读完本篇你会知道：**每个文件分别声明了什么，谁在什么时候读它，以及为什么它们是两个文件而不是一个。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| plist | Property List | 属性列表 |
| XML | Extensible Markup Language | 可扩展标记语言 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| APNs | Apple Push Notification service | 苹果推送通知服务 |
| SDK | Software Development Kit | 软件开发工具包 |
| API | Application Programming Interface | 应用程序编程接口 |

## 角色回顾

**负责：**应用对 iOS 和 App Store 的各项声明。**对应示例步骤：**B5、B6、R1、R6。

## 内部设计

两个文件都是**属性列表**（plist，Property List）：以 XML（Extensible Markup Language，可扩展标记语言）存储的键值字典，Xcode 把它们显示成表格。

两者的区别在于「信任」：

| | `Info.plist` | `AIPowerDict.entitlements` |
|---|---|---|
| 它说的是 | 「我是谁，我想要什么。」 | 「苹果允许我做什么。」 |
| 最终去处 | 应用包里一个可读的文件 | 封存在代码签名之内 |
| 拿什么核对 | 什么都不核对，它只是自我描述。 | 描述文件（provisioning profile）。描述文件里没有的权限，签名或安装时就会失败。 |
| 谁来读 | SpringBoard（主屏幕）、启动器、各个框架、App Store | 运行时的内核和系统服务 |
| 典型内容 | 标识符、版本号、权限说明文字、URL scheme | iCloud、推送通知、App Groups、钥匙串共享 |

### Info.plist：身份证

AIPowerDict 的键，按用途分组：

| 分组 | 键 | 值 | 含义 |
|---|---|---|---|
| 身份 | `CFBundleIdentifier` | `$(PRODUCT_BUNDLE_IDENTIFIER)` | 应用的唯一 ID |
| | `CFBundleExecutable` | `$(EXECUTABLE_NAME)` | 启动应用包里的哪个文件 |
| | `CFBundleShortVersionString` | `$(MARKETING_VERSION)` | 用户看到的版本号 |
| | `CFBundleVersion` | `$(CURRENT_PROJECT_VERSION)` | 构建号 |
| 隐私 | `NSCameraUsageDescription` | 「Camera is used to scan text…」 | 相机权限弹窗里显示的那句话 |
| | `NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription`、`NSPhotoLibraryUsageDescription` | … | 同上，用于语音输入和选取照片 |
| 外观 | `UILaunchScreen` | 空字典 | 使用空白的系统启动屏 |
| | `UISupportedInterfaceOrientations` | 竖屏 | iPhone 上允许的旋转方向 |
| 行为 | `UIApplicationSceneManifest` | 多场景：否 | 只有一个窗口 |
| | `CFBundleURLTypes` | scheme `aipowerdict` | 形如 `aipowerdict://referral?code=…` 的链接会打开应用 |
| | `UIBackgroundModes` | `remote-notification` | 可以被静默推送唤醒 |
| 合规 | `ITSAppUsesNonExemptEncryption` | `false` | 上传时跳过出口合规问题 |

那些 `$(…)` 值是**构建设置占位符**。源文件里从来不写真实的版本号，由构建过程来填（步骤 B5）。这样唯一的事实来源就留在了构建设置里。

很多现代项目根本看不到 `Info.plist`：设置 `GENERATE_INFOPLIST_FILE = YES` 后，Xcode 会根据 `INFOPLIST_KEY_…` 这类构建设置自动合成它。AIPowerDict 的测试 target 就是这么做的。

### Entitlements：许可证

```xml
<key>aps-environment</key>
<string>development</string>
<key>com.apple.developer.icloud-container-identifiers</key>
<array><string>iCloud.geekchow.aipowerdict</string></array>
<key>com.apple.developer.icloud-services</key>
<array><string>CloudKit</string></array>
<key>com.apple.developer.ubiquity-kvstore-identifier</key>
<string>$(TeamIdentifierPrefix)$(CFBundleIdentifier)</string>
```

四个键，三项能力：

- **推送通知**（`aps-environment`）：可以向 APNs（Apple Push Notification service，苹果推送通知服务）注册。
- **CloudKit**（两个 `icloud` 键）：可以读写指定的 iCloud 容器。
- **iCloud 键值存储**（`ubiquity-kvstore-identifier`）：可以在多台设备间同步少量设置。

这些键通常不用手敲。在 target 的 *Signing & Capabilities* 标签页里添加一项能力，Xcode 就会写入对应的键；如果用的是自动签名，它还会同步更新苹果那边的 App ID。具体机制见代码签名系列：[05.3 · App ID、能力与 Entitlements](../../../apple-code-signing-guide/zh/05-deep-dives/03-app-ids-and-entitlements.md)。

## 交互关系

*谁在什么时候读哪个文件？*

```mermaid
sequenceDiagram
    participant BS as 构建系统
    participant CS as codesign
    participant iOS as iOS（安装 / 启动）
    participant FW as 运行时的框架

    BS->>BS: 展开 Info.plist 中的 $(…)，<br/>写入应用包
    BS->>CS: 应用包 + .entitlements
    CS->>CS: 核对描述文件是否允许<br/>这些权限，嵌入签名
    iOS->>iOS: 安装：读取 Info.plist<br/>（标识符、图标、URL scheme）
    iOS->>iOS: 启动：校验签名，<br/>加载 entitlements
    FW->>iOS: 应用请求使用相机
    iOS-->>FW: 弹窗显示<br/>NSCameraUsageDescription
    FW->>iOS: 应用打开 CloudKit 容器
    iOS-->>FW: 仅当 entitlement<br/>列出它时才允许
```

## ⚓ 回到示例

**B5.** 构建过程把处理好的 plist 写进应用包。查看结果：

```bash
plutil -p AIPowerDict.app/Info.plist | grep -E 'Identifier|ShortVersion'
#  "CFBundleIdentifier" => "com.geekchow.AIPowerDict"
#  "CFBundleShortVersionString" => "1.0.4"
```

**B6.** `codesign` 把 entitlements 嵌入签名。查看它们：

```bash
codesign -d --entitlements - AIPowerDict.app
```

**R1.** 在任何一行 Swift 代码运行之前，iOS 就已经用 `CFBundleExecutable` 找到了要启动的文件，并通过 `UIApplicationSceneManifest` 得知这是一个单窗口应用。

**R6.** 保存「serendipity」对应的 `Word` 时，数据库的配置是 `cloudKitDatabase: .private("iCloud.geekchow.aipowerdict")`。`App/AIPowerDictApp.swift` 里的这个字符串必须与 entitlements 中的容器一致。代码负责点名容器，entitlement 负责证明有权使用它。

如果用户点的是扫描（Scan）标签页，第一次访问相机时就会显示 `NSCameraUsageDescription` 的文字。它的译文来自 `Resources/` 里的 `InfoPlist.strings`（见 [5.3（英文）](../../05-deep-dives/03-assets-and-resources.md)）。

## 故障表现

| 症状 | 原因 |
|---|---|
| 应用一碰相机就被终止，控制台提示缺少使用说明 | `Info.plist` 里没有对应的 `NS…UsageDescription` 键。 |
| CloudKit 调用因权限错误或「not entitled」而失败 | 缺少该 entitlement，或者它写的容器和代码里的不是同一个。 |
| 签名失败：「Provisioning profile doesn't include the … entitlement」 | 文件声称拥有描述文件并未授予的权限。 |
| 推送在开发环境正常，从 TestFlight 安装后却收不到 | 分发构建里 `aps-environment` 必须是 `production`。自动签名会在导出时替换它。 |
| 上传 App Store 因缺少用途说明被拒 | 某个链接进来的 SDK（Software Development Kit，软件开发工具包）引用了受保护的 API（Application Programming Interface，应用程序编程接口），而对应的键没有写。 |

---
← [05.1 · Project、Target 与 Scheme](01-project-targets-and-schemes.md) · 下一篇 → [5.3 · 资源与素材（英文）](../../05-deep-dives/03-assets-and-resources.md) · 返回[概念地图](../03-concept-map.md)
