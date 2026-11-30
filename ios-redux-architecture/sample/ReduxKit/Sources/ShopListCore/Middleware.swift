import ReduxKit

/// Logs every action and the state after the reducer ran.
public func loggingMiddleware(
    log: @escaping (String) -> Void = { print($0) }
) -> Middleware<AppState, AppAction> {
    return { getState, _ in
        return { next in
            return { action in
                log("→ \(action)")
                next(action)                       // the reducer runs in here
                let state = getState()
                log("  = \(state.list.items.count) items, \(state.remainingCount) to buy, filter: \(state.filter.rawValue)")
            }
        }
    }
}

/// Turns `.loadItems` into a network call, and its result into
/// `.loadSucceeded` / `.loadFailed`.
public func apiMiddleware(service: ShopListService) -> Middleware<AppState, AppAction> {
    return { _, dispatch in
        return { next in
            return { action in
                next(action)                       // let the reducer set isLoading = true
                guard case .loadItems = action else { return }
                Task { @MainActor in
                    do {
                        let items = try await service.fetchItems()
                        dispatch(.loadSucceeded(items))
                    } catch {
                        dispatch(.loadFailed(error.localizedDescription))
                    }
                }
            }
        }
    }
}

/// Saves the list whenever an action changed it (but not when the change came
/// from loading, which would just write back what we read).
public func persistenceMiddleware(service: ShopListService) -> Middleware<AppState, AppAction> {
    return { getState, _ in
        return { next in
            return { action in
                let before = getState().list.items
                next(action)
                let after = getState().list.items
                if case .loadSucceeded = action { return }
                guard after != before else { return }
                Task { try? await service.save(after) }
            }
        }
    }
}

/// Builds the store the app uses. One function, so the app and the tests
/// assemble it the same way.
@MainActor
public func makeShopListStore(
    service: ShopListService,
    initialState: AppState = AppState(),
    log: @escaping (String) -> Void = { print($0) }
) -> Store<AppState, AppAction> {
    Store(
        initialState: initialState,
        reducer: appReducer,
        middleware: [
            loggingMiddleware(log: log),
            apiMiddleware(service: service),
            persistenceMiddleware(service: service),
        ]
    )
}
