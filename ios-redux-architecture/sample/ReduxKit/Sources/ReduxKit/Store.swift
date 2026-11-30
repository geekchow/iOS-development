import Combine
import Foundation

/// A reducer is a pure function: (current state, action) -> next state.
public typealias Reducer<State, Action> = (State, Action) -> State

/// Anything that accepts an action.
public typealias Dispatch<Action> = (Action) -> Void

/// A middleware sits between `dispatch` and the reducer.
///
/// It receives read access to the state and the store's full `dispatch`,
/// and returns a function that wraps `next` (the rest of the chain).
/// It can log, transform, swallow, delay, or fan out actions, and it is the
/// one place where side effects (network, disk, analytics) are allowed.
public typealias Middleware<State, Action> =
    (_ getState: @escaping () -> State,
     _ dispatch: @escaping Dispatch<Action>)
    -> (_ next: @escaping Dispatch<Action>)
    -> Dispatch<Action>

/// The single source of truth.
///
/// - Holds the only copy of the app state (`state` is read-only from outside).
/// - The only way to change the state is `dispatch(_:)`.
/// - Notifies subscribers (UIKit) and `objectWillChange` (SwiftUI) after each change.
@MainActor
public final class Store<State, Action>: ObservableObject {

    public private(set) var state: State

    private let reducer: Reducer<State, Action>
    private var dispatchFunction: Dispatch<Action>!
    private var subscribers: [UUID: (State) -> Void] = [:]
    private var isReducing = false

    public init(
        initialState: State,
        reducer: @escaping Reducer<State, Action>,
        middleware: [Middleware<State, Action>] = []
    ) {
        self.state = initialState
        self.reducer = reducer

        // The innermost step of the chain: run the reducer.
        let reduce: Dispatch<Action> = { [unowned self] action in
            self.reduce(action)
        }

        // Wrap it with each middleware, so that middleware[0] runs first:
        // dispatch -> m0 -> m1 -> ... -> reduce
        self.dispatchFunction = middleware.reversed().reduce(reduce) { next, middleware in
            middleware(
                { [unowned self] in self.state },
                { [unowned self] action in self.dispatch(action) }
            )(next)
        }
    }

    /// The only way to request a state change.
    public func dispatch(_ action: Action) {
        dispatchFunction(action)
    }

    /// Registers a closure that is called with the current state immediately,
    /// and again after every dispatched action. Keep the returned
    /// `Subscription`; when it is cancelled or released, the closure is removed.
    public func subscribe(_ onChange: @escaping (State) -> Void) -> Subscription {
        let id = UUID()
        subscribers[id] = onChange
        onChange(state)
        return Subscription { [weak self] in
            self?.subscribers[id] = nil
        }
    }

    public var subscriberCount: Int { subscribers.count }

    private func reduce(_ action: Action) {
        precondition(!isReducing, "Reducers must not dispatch actions.")
        isReducing = true
        objectWillChange.send()               // SwiftUI
        state = reducer(state, action)
        isReducing = false
        for onChange in subscribers.values {  // UIKit (and anyone else)
            onChange(state)
        }
    }
}

/// A token for a store subscription. Store it in a property; cancel it, or let it
/// be released, to stop receiving updates.
@MainActor
public final class Subscription {
    private var onCancel: (@MainActor () -> Void)?

    init(onCancel: @escaping @MainActor () -> Void) {
        self.onCancel = onCancel
    }

    public func cancel() {
        onCancel?()
        onCancel = nil
    }

    deinit {
        // deinit is not main-actor isolated, so hop back to the main actor.
        if let onCancel {
            Task { @MainActor in onCancel() }
        }
    }
}
