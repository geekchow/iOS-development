import Foundation

/// One line on the shopping list.
public struct ShopItem: Equatable, Identifiable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var isBought: Bool

    public init(id: UUID, name: String, isBought: Bool = false) {
        self.id = id
        self.name = name
        self.isBought = isBought
    }
}

/// Which items the list screen shows.
public enum Filter: String, CaseIterable, Equatable, Sendable {
    case all = "All"
    case toBuy = "To buy"
    case bought = "Bought"
}

/// The "list" slice of the state: the items and the status of loading them.
public struct ListState: Equatable {
    public var items: [ShopItem] = []
    public var isLoading = false
    public var errorMessage: String?

    public init(items: [ShopItem] = [], isLoading: Bool = false, errorMessage: String? = nil) {
        self.items = items
        self.isLoading = isLoading
        self.errorMessage = errorMessage
    }
}

/// The whole app's state: a plain value, with nothing hidden anywhere else.
public struct AppState: Equatable {
    public var list = ListState()
    public var filter: Filter = .all

    public init(list: ListState = ListState(), filter: Filter = .all) {
        self.list = list
        self.filter = filter
    }
}
