# 05.5 · Views 与 ViewModels：一个界面的两半

> 英文原文：[5.5 — Views and ViewModels](../../05-deep-dives/05-views-and-viewmodels.md)
>
> **你在哪里：**第五篇深入专题。合起来组成一个界面的两个文件夹。
> **读完本篇你会知道：**一个界面如何拆成「画」和「决策」两半，这两半如何保持同步，以及 `Views/` 文件夹是怎么组织的。

## 缩写对照表

| 缩写 | 英文全称 | 中文 |
|---|---|---|
| MVVM | Model–View–ViewModel | 模型–视图–视图模型 |
| OCR | Optical Character Recognition | 光学字符识别 |
| UI | User Interface | 用户界面 |

## 角色回顾

**Views 负责：**用户看到和触碰的一切。**ViewModels 负责：**一个界面的状态，以及围绕这些状态做出的决策。**对应示例步骤：**R3、R4、R7。

## 内部设计

### 怎么拆

一个界面里有两类代码，它们改动的理由各不相同：

| | View | ViewModel |
|---|---|---|
| 什么时候改 | 设计变了 | 行为变了 |
| 里面装什么 | 布局、颜色、动画、手势 | 各种标志位、当前数据、校验、操作的先后顺序 |
| 例子 | 「加载时显示一个转圈」 | 「提交时开始加载，收到第一条回复时结束」 |
| 类型 | `struct … : View` | `@Observable class` |
| 生命周期 | 不停地被重建；廉价、用完即弃 | 界面需要它的状态多久，它就活多久 |
| 离开界面能测试吗？ | 不能 | 能 |

MVVM（Model–View–ViewModel，模型–视图–视图模型）就是这种拆分，再加上 [05.6](06-models-services-extensions.md) 里讲的 Models。ViewModel 字面意思就是「视图的模型」：界面需要知道的每一个事实，都以普通属性的形式放在这里。

### Views/：按功能组织

```
Views/
├── Lookup/       LookupView, WordDetailView, B2WordList
├── WordBook/     WordBookView, WordRowView
├── OCR/          OCRContainerView, CameraView
├── Review/       ReviewSessionView, EmptyReviewView
├── Membership/   MembershipView, QuotaHUD
├── Settings/     SettingsView, ReferralView
├── Components/   SearchBarView, WordChipView, VoiceInputButton   ← 跨功能复用
└── Theme/        AppTheme                                         ← 共享的颜色、字体、间距
```

六个功能文件夹，对应用户嘴里会说出的那些标签页和流程；另外两个共享文件夹放多个功能都要用的东西。（OCR 即 Optical Character Recognition，光学字符识别：从相机画面里读出文字。）

### ViewModels/：每个有状态的功能一个

```
ViewModels/
├── WordLookupViewModel.swift
├── WordBookViewModel.swift
├── OCRViewModel.swift
└── ReviewViewModel.swift
```

六个功能文件夹，只有四个 view model。Settings 和 Membership 直接从 environment 读取共享服务，自己没有需要单独管理的状态。是否新增 view model，看的是这个界面有没有值得拆出来的状态，而不是凑数。

### 两半如何保持同步

```swift
// ViewModels/WordLookupViewModel.swift
@MainActor
@Observable
class WordLookupViewModel {
    var searchText = ""
    var isLoading = false
    var showDetail = false
    var showPaywall = false
    var currentWord: Word?
    var errorMessage: String?

    private let aiService = AIService()

    func lookupWord(_ text: String, modelContext: ModelContext,
                    membership: MembershipService, usage: UsageTracker) async { … }
}
```

```swift
// Views/Lookup/LookupView.swift
struct LookupView: View {
    @Bindable var viewModel: WordLookupViewModel

    var body: some View {
        if viewModel.isLoading { /* spinner */ }
        else if let error = viewModel.errorMessage { /* retry page */ }
        else { SearchBarView(text: $viewModel.searchText, onSubmit: { … }) }
    }
}
```

把两者连起来的机制有三个：

- **`@Observable`** 让 SwiftUI 记下某个视图的 `body` 读过哪些属性。其中任何一个变化，这个视图就会重绘。没有人需要手动调用「刷新」。
- **`@Bindable`** 加上 `$` 前缀，建立双向连接：在搜索框里打字，会直接写进 `viewModel.searchText`。
- **`@MainActor`** 保证这些属性只会在主线程上被修改，而 UI（User Interface，用户界面）工作必须在主线程上进行。

*用户、View、ViewModel 三者之间是怎样一个循环？*

```mermaid
flowchart LR
    U(["用户"]) -->|"点击、输入"| V["View<br/>（LookupView）"]
    V -->|"调用方法：<br/>lookupWord(…)"| VM["ViewModel<br/>（WordLookupViewModel）"]
    VM -->|"请求"| SM["Services + Models"]
    SM -->|"结果"| VM
    VM -->|"修改属性：<br/>isLoading、currentWord"| VM
    VM -.->|"@Observable：<br/>SwiftUI 重绘"| V
    V -->|"像素"| U
```

数据沿着这个环单向流动：意图以方法调用的形式向下传，状态以被观察的属性的形式传回来。View 从不越过 ViewModel 去直接找 Service。

## 交互关系

- **← App（05.4）：**`ContentView` 创建 view model 并传进来；共享服务则通过 `@Environment` 到达。
- **→ Services、Models（05.6）：**由 view model 调用。在 AIPowerDict 里，视图把 environment 中的 `modelContext`、`membership` 和 `usage` 作为参数传给 `lookupWord`，因为 view model 自己读不到 SwiftUI 的 environment。
- **→ Resources（05.3）：**视图按 key 查文字、按名字查颜色。
- **Views → Models 直连：***读取*是允许的。`LookupView` 用 `@Query(sort: \SearchHistory.timestamp, order: .reverse)` 列出最近的搜索记录。这是 SwiftData 的一个特性，能让视图与数据库保持同步。

## ⚓ 回到示例

**R3.** 用户输入「serendipity」。每一次按键都经由 `$viewModel.searchText` 进入 view model。提交时，`LookupView` 执行：

```swift
await viewModel.lookupWord(text, modelContext: modelContext,
                           membership: membership, usage: usage)
```

视图做的事就这么多。答案来自缓存还是网络，它一无所知。

**R4.** 在 `lookupWord` 内部，view model 设置 `isLoading = true`。`LookupView.body` 之前读过 `isLoading`，于是 SwiftUI 重绘它，显示出转圈。随后 view model 按顺序做出决策：清洗文本、查缓存、查配额、调用服务。（这些调用的另一端在 05.6 里。）

**R7.** 结果到达后，view model 设置 `currentWord`、`isLoading = false` 和 `showDetail = true`。视图的导航绑定在 `showDetail` 上，于是 `WordDetailView(word:viewModel:)` 出现。如果配额已经用完，view model 会改为设置 `showPaywall = true`，同一个视图就会弹出付费墙。一个标志位，对应一个可见结果。

## 故障表现

| 症状 | 原因 |
|---|---|
| 数据变了，界面却不更新 | 这个类没有标 `@Observable`，或者视图保存的是一份拷贝而不是引用。 |
| 切换标签页时状态被重置 | view model 是在某个会被重建的视图里创建的。应该像 `ContentView` 那样，用 `@State` 在更高层持有它。 |
| 一个 1000 行的视图文件 | 里面混进了本该放在 view model 的逻辑，或者本该放进 `Components/` 的子视图。 |
| view model 为了布局类型而导入 SwiftUI | 拆分出现了渗漏。view model 应该暴露事实（「正在加载」），而不是外观（「转圈的颜色」）。 |
| 紫色运行时警告「Publishing changes from background threads」，或 Swift 6 的隔离错误 | 在主线程之外修改了状态。给 view model 加上 `@MainActor` 就能避免。 |

---
← [05.4 · App 文件夹：程序入口与全局装配](04-app-entry-point.md) · 下一篇 → [05.6 · Models、Services 与 Extensions](06-models-services-extensions.md) · 返回[概念地图](../03-concept-map.md)
