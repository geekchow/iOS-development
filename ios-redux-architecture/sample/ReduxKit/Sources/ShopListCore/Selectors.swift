/// Selectors: values derived from the state. They are computed, never stored,
/// so they can never go out of sync with the state.
extension AppState {
    public var visibleItems: [ShopItem] {
        switch filter {
        case .all: return list.items
        case .toBuy: return list.items.filter { !$0.isBought }
        case .bought: return list.items.filter { $0.isBought }
        }
    }

    public var remainingCount: Int {
        list.items.filter { !$0.isBought }.count
    }

    public var progress: Double {
        list.items.isEmpty ? 0 : Double(list.items.count - remainingCount) / Double(list.items.count)
    }
}
