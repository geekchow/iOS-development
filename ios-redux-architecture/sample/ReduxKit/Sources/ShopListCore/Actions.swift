import Foundation

/// Everything that can happen in ShopList, as plain data.
public enum AppAction: Equatable {
    // User intents
    case addItem(id: UUID, name: String)
    case toggleItem(id: UUID)
    case deleteItem(id: UUID)
    case clearBought
    case setFilter(Filter)

    // Async lifecycle of "load the saved list"
    case loadItems
    case loadSucceeded([ShopItem])
    case loadFailed(String)
}

extension AppAction {
    /// Action creator. The reducer must be pure, so the random part (the new
    /// UUID) is produced here, before dispatch, not inside the reducer.
    public static func add(_ name: String) -> AppAction {
        .addItem(id: UUID(), name: name)
    }
}
