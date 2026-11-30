// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ReduxKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "ReduxKit", targets: ["ReduxKit"]),
        .library(name: "ShopListCore", targets: ["ShopListCore"]),
    ],
    targets: [
        // The ~100-line Redux library: Store, Reducer, Middleware, Subscription.
        .target(name: "ReduxKit"),
        // The app's domain: state, actions, reducers, middleware, selectors.
        // No UIKit, no SwiftUI, so it builds and tests on macOS.
        .target(name: "ShopListCore", dependencies: ["ReduxKit"]),
        .testTarget(name: "ShopListCoreTests", dependencies: ["ShopListCore", "ReduxKit"]),
    ]
)
