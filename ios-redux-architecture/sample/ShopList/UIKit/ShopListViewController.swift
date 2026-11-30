import ReduxKit
import ShopListCore
import UIKit

/// A "dumb" view controller: it renders whatever state it is given and turns
/// user gestures into actions. It never changes data itself.
final class ShopListViewController: UITableViewController {

    private let store: Store<AppState, AppAction>
    private var subscription: Subscription?
    private var items: [ShopItem] = []

    private let filterControl = UISegmentedControl(items: Filter.allCases.map(\.rawValue))
    private let spinner = UIActivityIndicatorView(style: .medium)

    init(store: Store<AppState, AppAction>) {
        self.store = store
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "ShopList"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "item")

        navigationItem.titleView = filterControl
        filterControl.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.store.dispatch(.setFilter(Filter.allCases[self.filterControl.selectedSegmentIndex]))
        }, for: .valueChanged)

        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .add, primaryAction: UIAction { [weak self] _ in
            self?.promptForNewItem()
        })
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: spinner)

        // Connect: render now, and again after every change.
        subscription = store.subscribe { [weak self] state in
            self?.render(state)
        }
    }

    // MARK: - State -> UI

    private func render(_ state: AppState) {
        filterControl.selectedSegmentIndex = Filter.allCases.firstIndex(of: state.filter) ?? 0
        state.list.isLoading ? spinner.startAnimating() : spinner.stopAnimating()

        if let message = state.list.errorMessage {
            tableView.backgroundView = label(message)
        } else if state.visibleItems.isEmpty && !state.list.isLoading {
            tableView.backgroundView = label("Nothing here")
        } else {
            tableView.backgroundView = nil
        }

        guard state.visibleItems != items else { return } // skip work when nothing visible changed
        items = state.visibleItems
        tableView.reloadData()
    }

    private func label(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textAlignment = .center
        label.textColor = .secondaryLabel
        return label
    }

    // MARK: - UI -> Actions

    private func promptForNewItem() {
        let alert = UIAlertController(title: "New item", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "e.g. Apples" }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Add", style: .default) { [weak self, weak alert] _ in
            self?.store.dispatch(.add(alert?.textFields?.first?.text ?? ""))
        })
        present(alert, animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "item", for: indexPath)
        let item = items[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = item.name
        content.textProperties.color = item.isBought ? .secondaryLabel : .label
        cell.contentConfiguration = content
        cell.accessoryType = item.isBought ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        store.dispatch(.toggleItem(id: items[indexPath.row].id))
    }

    override func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let id = items[indexPath.row].id
        let delete = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            self?.store.dispatch(.deleteItem(id: id))
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [delete])
    }
}
