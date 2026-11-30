import ReduxKit
import ShopListCore
import SwiftUI
import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    /// The one store. Created once, injected everywhere.
    private let store = makeShopListStore(service: FakeShopListService())

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        // Tab 1: UIKit, connected with store.subscribe
        let list = UINavigationController(rootViewController: ShopListViewController(store: store))
        list.tabBarItem = UITabBarItem(title: "List", image: UIImage(systemName: "checklist"), tag: 0)

        // Tab 2: SwiftUI, connected through ObservableObject
        let summary = UIHostingController(rootView: SummaryView().environmentObject(store))
        summary.tabBarItem = UITabBarItem(title: "Summary", image: UIImage(systemName: "chart.pie"), tag: 1)

        let tabs = UITabBarController()
        tabs.viewControllers = [list, summary]

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        self.window = window

        store.dispatch(.loadItems)
    }
}
