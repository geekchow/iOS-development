#if canImport(SwiftUI)
import SwiftUI
#endif

extension Store {
    /// Subscribes to one derived value. `onChange` runs immediately, then only
    /// when the selected value actually changes (like ReSwift's
    /// `select(...).skipRepeats()`).
    public func subscribe<Value: Equatable>(
        select: @escaping (State) -> Value,
        _ onChange: @escaping (Value) -> Void
    ) -> Subscription {
        var last: Value?
        return subscribe { state in
            let value = select(state)
            guard value != last else { return }
            last = value
            onChange(value)
        }
    }
}

#if canImport(SwiftUI)
extension Store {
    /// A SwiftUI binding that reads from the state and writes by dispatching,
    /// so controls like Picker and Toggle never mutate state directly.
    public func binding<Value>(
        _ get: @escaping (State) -> Value,
        send action: @escaping (Value) -> Action
    ) -> Binding<Value> {
        Binding(
            get: { get(self.state) },
            set: { self.dispatch(action($0)) }
        )
    }
}
#endif
