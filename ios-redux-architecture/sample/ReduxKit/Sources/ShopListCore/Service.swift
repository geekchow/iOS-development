import Foundation

/// The outside world, behind a protocol so tests can replace it.
public protocol ShopListService: Sendable {
    func fetchItems() async throws -> [ShopItem]
    func save(_ items: [ShopItem]) async throws
}

/// Stands in for a backend: returns a canned list after a short delay,
/// and keeps whatever you save in memory.
public actor FakeShopListService: ShopListService {
    private var stored: [ShopItem] = [
        ShopItem(id: UUID(), name: "Milk"),
        ShopItem(id: UUID(), name: "Eggs", isBought: true),
        ShopItem(id: UUID(), name: "Coffee beans"),
    ]
    private let delay: Duration

    public init(delay: Duration = .milliseconds(800)) {
        self.delay = delay
    }

    public func fetchItems() async throws -> [ShopItem] {
        let response = stored             // the server answers with what it had when asked
        try await Task.sleep(for: delay)  // ...and the answer takes a while to arrive
        return response
    }

    public func save(_ items: [ShopItem]) async throws {
        stored = items
    }
}
