# 00 · Xcode 工程结构解剖：系列导读

> 英文原文：[Anatomy of an iOS App Project: A Guided Tour](../00-overview.md)
>
> **你在哪里：**这是一个系列的入口。本系列要讲清楚 Xcode 项目导航器（Project Navigator）里那些文件夹和文件分别是什么，以及它们如何拼成一个应用。
> **读完本篇你会知道：**整个领域的地图、推荐的阅读顺序，以及每篇文章都会回头引用的真实项目 AIPowerDict。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| API | Application Programming Interface | 应用程序编程接口 |
| APNs | Apple Push Notification service | 苹果推送通知服务 |
| CI | Continuous Integration | 持续集成 |
| IAP | In-App Purchase | 应用内购买 |
| IPA | iOS App Store Package | iOS 应用安装包（上传或安装用的 `.ipa` 文件） |
| JSON | JavaScript Object Notation | JavaScript 对象表示法 |
| MVVM | Model-View-ViewModel | 模型-视图-视图模型 |
| OCR | Optical Character Recognition | 光学字符识别 |
| plist | property list | 属性列表 |
| SDK | Software Development Kit | 软件开发工具包 |
| SPM | Swift Package Manager | Swift 包管理器 |
| TTS | Text To Speech | 文本转语音 |
| UI | User Interface | 用户界面 |
| URL | Uniform Resource Locator | 统一资源定位符 |
| XML | Extensible Markup Language | 可扩展标记语言 |
| YAML | YAML Ain't Markup Language | 一种配置文件格式 |

## 打开工程，先看左边栏

在 Xcode 里随便打开一个 iOS 项目，左侧边栏大致长这样：

```
AIPowerDict                      ← 项目（project）
├── AIPowerDict                  ← 应用 target 的文件夹
│   ├── AIPowerDict.entitlements
│   ├── Assets.xcassets
│   ├── Info.plist
│   ├── App/
│   ├── Extensions/
│   ├── Models/
│   ├── Resources/
│   ├── Services/
│   ├── ViewModels/
│   └── Views/
├── AIPowerDictUITests           ← UI 测试 target 的文件夹
├── Products
│   ├── AIPowerDict.app
│   └── AIPowerDictUITests.xctest
└── Package Dependencies
    ├── Sentry 8.58.0
    └── TelemetryDeck 2.11.0
```

它看上去只是一棵普通的目录树，但里面的条目其实属于四种性质完全不同的东西：

- 有些是**苹果定下的规矩**（`Info.plist`、`.entitlements`、`Assets.xcassets`）：系统或构建工具会读取它们，所以名字和格式都是固定的；
- 有些是**团队约定**（`App`、`Models`、`Views`、`ViewModels`、`Services`、`Extensions`）：叫什么名字 Xcode 根本不在乎；
- 有些是**产出物而不是输入**（`Products`）；
- 有些是**别人写的代码**（`Package Dependencies`）。

本系列先把这棵树按这四类分拣清楚，再跟着一次构建、一次用户操作，把所有部分走一遍。

## 系列目录

| # | 文章 | 回答的问题 |
|---|---|---|
| 1 | [工程为什么长这样](01-why.md) | 是哪些问题逼出了这种结构？ |
| 2 | [Xcode 项目是什么，不是什么（英文）](../02-what.md) | 「项目」和那些文件夹有什么区别？ |
| 3 | [概念地图（英文）](../03-concept-map.md) | 都有哪些部件，各归谁管？ |
| 4 | [贯穿示例（英文）](../04-running-example.md) | 一次构建、一次查词，各发生了什么？ |
| 5.1 | [Project、Target 与 Scheme（英文）](../05-deep-dives/01-project-targets-and-schemes.md) | 由谁决定构建什么、怎么构建？ |
| 5.2 | [Info.plist 与 entitlements（英文）](../05-deep-dives/02-info-plist-and-entitlements.md) | 应用如何向系统介绍自己？ |
| 5.3 | [资源与素材（英文）](../05-deep-dives/03-assets-and-resources.md) | 图片、颜色、字符串和配置放在哪里？ |
| 5.4 | [App 文件夹：程序入口（英文）](../05-deep-dives/04-app-entry-point.md) | 我的代码从哪里开始，在那里装配了什么？ |
| 5.5 | [Views 与 ViewModels（英文）](../05-deep-dives/05-views-and-viewmodels.md) | 一个页面如何拆成「画」和「决策」两部分？ |
| 5.6 | [Models、Services 与 Extensions（英文）](../05-deep-dives/06-models-services-extensions.md) | 数据和对外部世界的访问放在哪里？ |
| 5.7 | [包依赖（英文）](../05-deep-dives/07-package-dependencies.md) | 第三方代码是怎么进来的？ |
| 5.8 | [产物与测试（英文）](../05-deep-dives/08-products-and-tests.md) | 最后产出什么，又怎么测试？ |
| 6 | [完整演练（英文）](../06-walkthrough.md) | 一次构建加一次查词，从头到尾、完整深度 |
| 7 | [常见陷阱与下一步（英文）](../07-next-steps.md) | 常见错误，以及接下来该看什么 |

## 一张图看全貌

*一个 iOS 工程由哪些部分组成，又怎么分组？*

```mermaid
mindmap
  root((iOS 应用工程))
    要解决的问题
      众多输入变成<br/>一个签名的包
      系统要在运行前<br/>先认识应用
      代码规模增长<br/>仍要好找
      复用代码<br/>而不复制
    核心概念
      Project 项目
      Target 目标
      构建设置与构建阶段
      Scheme 方案
      App bundle 应用包
      MVVM 分层
    关键角色
      工程文件
        决定构建什么
      Info.plist 与 entitlements
        向系统描述应用
      Assets 与 Resources
        非代码内容
      App 文件夹
        入口与装配
      Views 与 ViewModels
        页面及其状态
      Models 与 Services
        数据与外部世界
      Package Dependencies
        第三方代码
      Products 与测试
        产出与验证
    贯穿示例
      在 Xcode 里点 Run
      查询单词<br/>serendipity
      UI 测试重复一遍
    关键流程
      构建期
      运行期
      命中缓存还是走网络
```

## 一段话讲清核心思想

Xcode **项目（project）**是一本菜谱。里面的每个 **target** 是一道菜的做法：把一组输入变成一个**产物（product）**。对应用 target 来说，输入包括：Swift 源文件（编译成一个可执行文件）、素材目录和资源文件（编译或复制到可执行文件旁边）、`Info.plist`（应用的身份证，由系统读取），以及 entitlements 文件（权限声明，会被封进代码签名里）。产物是 `AIPowerDict.app`，一个被称为**包（bundle）**的文件夹。在源文件内部，`App`、`Views`、`ViewModels`、`Models`、`Services`、`Extensions` 这几个子文件夹是一种叫 MVVM（Model-View-ViewModel，模型-视图-视图模型）的人为约定，用来把「画界面」「做决策」「数据」「访问外部世界」四件事分开。编译器最终会把它们统统压平，编进同一个可执行文件。

---
下一篇 → [01 · 工程为什么长这样](01-why.md)
