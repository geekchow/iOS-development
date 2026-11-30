import Foundation
import ReduxKit

/// Owns the `list` slice. Pure: no I/O, no clocks, no random numbers.
public func listReducer(_ state: ListState, _ action: AppAction) -> ListState {
    var state = state
    switch action {
    case let .addItem(id, name):
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return state }
        state.items.append(ShopItem(id: id, name: trimmed))

    case let .toggleItem(id):
        if let index = state.items.firstIndex(where: { $0.id == id }) {
            state.items[index].isBought.toggle()
        }

    case let .deleteItem(id):
        state.items.removeAll { $0.id == id }

    case .clearBought:
        state.items.removeAll { $0.isBought }

    case .loadItems:
        state.isLoading = true
        state.errorMessage = nil

    case let .loadSucceeded(items):
        state.isLoading = false
        state.items = items

    case let .loadFailed(message):
        state.isLoading = false
        state.errorMessage = message

    case .setFilter:
        break // not this reducer's business
    }
    return state
}

/// Owns the `filter` slice.
public func filterReducer(_ state: Filter, _ action: AppAction) -> Filter {
    if case let .setFilter(filter) = action { return filter }
    return state
}

/// The root reducer: each slice is handled by the reducer that owns it.
/// (Written out by hand here; `combineReducers` + `pullback` in ReduxKit
/// build the same thing generically.)
public func appReducer(_ state: AppState, _ action: AppAction) -> AppState {
    AppState(
        list: listReducer(state.list, action),
        filter: filterReducer(state.filter, action)
    )
}
