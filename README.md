# iOS Development

## Articles

- [Apple Code Signing, In Depth](apple-code-signing-guide/00-overview.md): a series on developer accounts, signing certificates, provisioning profiles, `codesign`, on-device verification, and distribution.
- [Anatomy of an iOS App Project](ios-project-anatomy/00-overview.md): what each entry in the Xcode navigator is (project, targets, `Info.plist`, entitlements, asset catalog, resources, MVVM folders, packages, products, tests) and how they combine into a signed `.app`, traced through one build and one word lookup in the **AIPowerDict** app.
- [Redux on iOS: An Implementation Series](ios-redux-architecture/00-overview.md): building the Redux architecture into an iOS app by hand. Covers state, actions, pure reducers, a store written from scratch, middleware for logging, networking, and persistence, connecting one store to both UIKit and SwiftUI, and testing every layer, with the **ShopList** sample (a Swift package with 15 tests plus an iOS app) and an [interactive Redux flow demo](ios-redux-architecture/demo/redux-flow.html). Based on Accenture iX Turkey's *Redux Architecture in iOS Applications*.
- [iOS App Startup: An Introduction](ios-app-startup/00-overview.md): from tapping the icon to the first frame. Covers `main`/`UIApplicationMain`, AppDelegate, SceneDelegate, UIWindow, the root view controller, the view controller lifecycle, and a line-by-line look at a `[weak self]` button closure, with the **LaunchLab** sample app and an [interactive launch-sequence demo](ios-app-startup/demo/launch-sequence.html).
