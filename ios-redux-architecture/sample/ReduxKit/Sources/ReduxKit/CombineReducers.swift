/// Runs several reducers over the same state, in order.
/// Each one sees the result of the previous one.
public func combineReducers<State, Action>(
    _ reducers: Reducer<State, Action>...
) -> Reducer<State, Action> {
    return { state, action in
        reducers.reduce(state) { current, reducer in reducer(current, action) }
    }
}

/// Lifts a reducer that only knows about one slice of the state
/// (`keyPath`) into a reducer over the whole state.
public func pullback<State, Slice, Action>(
    _ reducer: @escaping Reducer<Slice, Action>,
    at keyPath: WritableKeyPath<State, Slice>
) -> Reducer<State, Action> {
    return { state, action in
        var state = state
        state[keyPath: keyPath] = reducer(state[keyPath: keyPath], action)
        return state
    }
}
