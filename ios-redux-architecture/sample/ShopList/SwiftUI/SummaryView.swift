import ReduxKit
import ShopListCore
import SwiftUI

/// The same store, seen from SwiftUI. `Store` is an `ObservableObject`, so the
/// view re-renders after every dispatched action.
struct SummaryView: View {
    @EnvironmentObject private var store: Store<AppState, AppAction>

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ProgressView(value: store.state.progress) {
                        Text("\(store.state.remainingCount) of \(store.state.list.items.count) left to buy")
                    }
                }
                Section("Bought") {
                    ForEach(store.state.list.items.filter(\.isBought)) { item in
                        Button(item.name) { store.dispatch(.toggleItem(id: item.id)) }
                    }
                }
                Section {
                    Button("Clear bought items", role: .destructive) { store.dispatch(.clearBought) }
                        .disabled(store.state.remainingCount == store.state.list.items.count)
                    Button("Reload from server") { store.dispatch(.loadItems) }
                        .disabled(store.state.list.isLoading)
                }
            }
            .navigationTitle("Summary")
        }
    }
}
