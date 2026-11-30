import XCTest
import ReduxKit
@testable import ShopListCore

/// Reducers are pure functions: state in, action in, state out.
/// No store, no mocks, no waiting.
final class ReducerTests: XCTestCase {
    let milkID = UUID()

    func testAddItemAppendsTrimmedName() {
        let state = appReducer(AppState(), .addItem(id: milkID, name: "  Milk "))
        XCTAssertEqual(state.list.items, [ShopItem(id: milkID, name: "Milk")])
    }

    func testAddBlankItemIsIgnored() {
        let state = appReducer(AppState(), .addItem(id: milkID, name: "   "))
        XCTAssertEqual(state, AppState())
    }

    func testToggleFlipsOnlyTheMatchingItem() {
        let eggs = ShopItem(id: UUID(), name: "Eggs")
        let start = AppState(list: ListState(items: [ShopItem(id: milkID, name: "Milk"), eggs]))
        let state = appReducer(start, .toggleItem(id: milkID))
        XCTAssertTrue(state.list.items[0].isBought)
        XCTAssertEqual(state.list.items[1], eggs)
    }

    func testReducerDoesNotMutateItsInput() {
        let start = AppState(list: ListState(items: [ShopItem(id: milkID, name: "Milk")]))
        _ = appReducer(start, .deleteItem(id: milkID))
        XCTAssertEqual(start.list.items.count, 1) // value types: the old state is untouched
    }

    func testLoadLifecycle() {
        var state = appReducer(AppState(), .loadItems)
        XCTAssertTrue(state.list.isLoading)

        state = appReducer(state, .loadFailed("Offline"))
        XCTAssertFalse(state.list.isLoading)
        XCTAssertEqual(state.list.errorMessage, "Offline")

        state = appReducer(state, .loadItems)
        XCTAssertNil(state.list.errorMessage)
    }

    func testFilterAndSelectors() {
        let items = [
            ShopItem(id: UUID(), name: "Milk"),
            ShopItem(id: UUID(), name: "Eggs", isBought: true),
        ]
        var state = AppState(list: ListState(items: items))
        XCTAssertEqual(state.remainingCount, 1)
        XCTAssertEqual(state.progress, 0.5)

        state = appReducer(state, .setFilter(.bought))
        XCTAssertEqual(state.visibleItems.map(\.name), ["Eggs"])
    }

    func testCombineReducersAndPullbackMatchHandWrittenRoot() {
        let generic: Reducer<AppState, AppAction> = combineReducers(
            pullback(listReducer, at: \AppState.list),
            pullback(filterReducer, at: \AppState.filter)
        )
        let actions: [AppAction] = [
            .addItem(id: milkID, name: "Milk"), .toggleItem(id: milkID),
            .setFilter(.toBuy), .loadItems, .loadFailed("x"),
        ]
        var a = AppState(), b = AppState()
        for action in actions {
            a = appReducer(a, action)
            b = generic(b, action)
            XCTAssertEqual(a, b)
        }
    }
}
