import SwiftUI
import XCTest
import ReduxKit
@testable import ShopListCore

/// A service whose answers the test controls.
struct StubService: ShopListService {
    var result: Result<[ShopItem], Error>
    func fetchItems() async throws -> [ShopItem] { try result.get() }
    func save(_ items: [ShopItem]) async throws {}
}

struct Offline: LocalizedError {
    var errorDescription: String? { "Offline" }
}

@MainActor
final class StoreTests: XCTestCase {

    func testSubscriberGetsCurrentStateThenEveryChange() {
        let store = Store(initialState: AppState(), reducer: appReducer)
        var seen: [Int] = []
        let subscription = store.subscribe { seen.append($0.list.items.count) }

        store.dispatch(.add("Milk"))
        store.dispatch(.add("Eggs"))

        XCTAssertEqual(seen, [0, 1, 2])
        subscription.cancel()
        store.dispatch(.add("Tea"))
        XCTAssertEqual(seen, [0, 1, 2], "no updates after cancel")
    }

    func testSelectSubscriptionSkipsRepeats() {
        let store = Store(initialState: AppState(), reducer: appReducer)
        var filters: [Filter] = []
        let subscription = store.subscribe(select: \.filter) { filters.append($0) }

        store.dispatch(.add("Milk"))          // filter unchanged: no call
        store.dispatch(.setFilter(.bought))
        store.dispatch(.setFilter(.bought))   // same value: no call

        XCTAssertEqual(filters, [.all, .bought])
        subscription.cancel()
    }

    func testBindingDispatchesInsteadOfMutating() {
        let store = Store(initialState: AppState(), reducer: appReducer)
        let binding = store.binding(\.filter, send: AppAction.setFilter)
        XCTAssertEqual(binding.wrappedValue, .all)
        binding.wrappedValue = .toBuy
        XCTAssertEqual(store.state.filter, .toBuy)
    }

    func testMiddlewareRunsInOrderAroundTheReducer() {
        var trace: [String] = []
        func tracer(_ name: String) -> Middleware<AppState, AppAction> {
            { _, _ in { next in { action in
                trace.append("\(name) before")
                next(action)
                trace.append("\(name) after")
            } } }
        }
        let store = Store(
            initialState: AppState(),
            reducer: { state, action in trace.append("reducer"); return appReducer(state, action) },
            middleware: [tracer("A"), tracer("B")]
        )
        store.dispatch(.setFilter(.bought))
        XCTAssertEqual(trace, ["A before", "B before", "reducer", "B after", "A after"])
    }

    func testMiddlewareCanSwallowAnAction() {
        let blockDeletes: Middleware<AppState, AppAction> = { _, _ in { next in { action in
            if case .deleteItem = action { return } // never reaches the reducer
            next(action)
        } } }
        let id = UUID()
        let store = Store(initialState: AppState(), reducer: appReducer, middleware: [blockDeletes])
        store.dispatch(.addItem(id: id, name: "Milk"))
        store.dispatch(.deleteItem(id: id))
        XCTAssertEqual(store.state.list.items.count, 1)
    }

    func testLoadItemsSuccess() async {
        let items = [ShopItem(id: UUID(), name: "Bread")]
        let store = makeShopListStore(service: StubService(result: .success(items)), log: { _ in })

        let done = expectation(description: "loaded")
        var states: [ListState] = []
        let subscription = store.subscribe { state in
            states.append(state.list)
            if !state.list.items.isEmpty { done.fulfill() }
        }

        store.dispatch(.loadItems)
        await fulfillment(of: [done], timeout: 1)

        XCTAssertEqual(states.map(\.isLoading), [false, true, false])
        XCTAssertEqual(store.state.list.items, items)
        subscription.cancel()
    }

    func testLoadItemsFailure() async {
        let store = makeShopListStore(service: StubService(result: .failure(Offline())), log: { _ in })
        let done = expectation(description: "failed")
        let subscription = store.subscribe { if $0.list.errorMessage != nil { done.fulfill() } }

        store.dispatch(.loadItems)
        await fulfillment(of: [done], timeout: 1)

        XCTAssertEqual(store.state.list.errorMessage, "Offline")
        XCTAssertFalse(store.state.list.isLoading)
        subscription.cancel()
    }

    func testLoggingMiddlewareLogsActionAndResult() {
        var lines: [String] = []
        let store = makeShopListStore(service: StubService(result: .success([])), log: { lines.append($0) })
        store.dispatch(.add("Milk"))
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasPrefix("→ addItem"))
        XCTAssertEqual(lines[1], "  = 1 items, 1 to buy, filter: All")
    }
}
