//
//  TaskListViewController.swift
//  Taskomatic-iOS
//
//  Displays user's Taskomatic tasks with search (title/description/date),
//  Pending/Completed/All filters, completion toggle, CRUD, focus action,
//  and access to the isolated Missed-Day Simulator Demo.
//

import UIKit

class TaskListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating {

    private let filterControl = UISegmentedControl(items: [
        L("tasks.filter.pending"),
        L("tasks.filter.completed"),
        L("tasks.filter.all")
    ])
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let emptyLabel = UILabel()
    private let refreshControl = UIRefreshControl()
    private let searchController = UISearchController(searchResultsController: nil)

    private var allTasks: [TaskItem] = []
    private var visibleTasks: [TaskItem] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupViews()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadTasks()
    }

    private func setupNavigation() {
        title = L("tasks.title")
        navigationController?.navigationBar.prefersLargeTitles = true

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: L("tasks.demoButton"),
            style: .plain,
            target: self,
            action: #selector(openDemoTapped)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add,
            target: self,
            action: #selector(addTapped)
        )

        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = L("tasks.searchPlaceholder")
        navigationItem.searchController = searchController
        definesPresentationContext = true
    }

    private func setupViews() {
        view.backgroundColor = .systemGroupedBackground

        filterControl.selectedSegmentIndex = 0
        filterControl.translatesAutoresizingMaskIntoConstraints = false
        filterControl.addTarget(self, action: #selector(filterChanged), for: .valueChanged)

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "TaskCell")

        refreshControl.addTarget(self, action: #selector(refreshPulled), for: .valueChanged)
        tableView.refreshControl = refreshControl

        emptyLabel.font = .preferredFont(forTextStyle: .body)
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0

        view.addSubview(filterControl)
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            filterControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            filterControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            filterControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: filterControl.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func loadTasks() {
        Task {
            do {
                let fetched = try await APIService.shared.fetchTasks()
                // Reconcile daily recurring tasks if a new calendar day started.
                var reconciledList: [TaskItem] = []
                for task in fetched {
                    let reconciled = task.reconciledForNewDay()
                    if reconciled != task {
                        let saved = (try? await APIService.shared.updateTask(reconciled)) ?? reconciled
                        reconciledList.append(saved)
                    } else {
                        reconciledList.append(task)
                    }
                }
                self.allTasks = reconciledList
                self.applyFilters()
                self.refreshControl.endRefreshing()
            } catch {
                self.refreshControl.endRefreshing()
                self.applyFilters()
                self.showAlert(title: L("common.error"), message: error.localizedDescription)
            }
        }
    }

    private func applyFilters() {
        let filter = TaskFilter(rawValue: filterControl.selectedSegmentIndex) ?? .pending
        let query = searchController.searchBar.text ?? ""
        visibleTasks = TaskItem.filterAndSearch(tasks: allTasks, filter: filter, query: query)

        if visibleTasks.isEmpty {
            switch filter {
            case .pending: emptyLabel.text = L("tasks.empty.pending")
            case .completed: emptyLabel.text = L("tasks.empty.completed")
            case .all: emptyLabel.text = L("tasks.empty.all")
            }
            tableView.backgroundView = emptyLabel
        } else {
            tableView.backgroundView = nil
        }

        tableView.reloadData()
    }

    // MARK: - Actions

    @objc private func filterChanged() {
        applyFilters()
    }

    @objc private func refreshPulled() {
        loadTasks()
    }

    @objc private func addTapped() {
        openEditor(for: nil)
    }

    @objc private func openDemoTapped() {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let demoVC = storyboard.instantiateViewController(withIdentifier: "CalculatorDemoViewController")
        let nav = UINavigationController(rootViewController: demoVC)
        present(nav, animated: true)
    }

    private func openEditor(for task: TaskItem?) {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        guard let editVC = storyboard.instantiateViewController(withIdentifier: "TaskEditViewController") as? TaskEditViewController else {
            return
        }
        editVC.existingTask = task
        editVC.onSaved = { [weak self] savedTask in
            if let index = self?.allTasks.firstIndex(where: { $0.id == savedTask.id }) {
                self?.allTasks[index] = savedTask
            } else {
                self?.allTasks.append(savedTask)
            }
            self?.applyFilters()
        }
        let nav = UINavigationController(rootViewController: editVC)
        present(nav, animated: true)
    }

    private func toggleComplete(at indexPath: IndexPath) {
        let task = visibleTasks[indexPath.row]
        let updated = task.toggledCompletion()
        Task {
            do {
                let saved = try await APIService.shared.updateTask(updated)
                await DeviceService.shared.syncReminder(for: saved)
                if let index = allTasks.firstIndex(where: { $0.id == saved.id }) {
                    allTasks[index] = saved
                }
                applyFilters()
            } catch {
                showAlert(title: L("common.error"), message: error.localizedDescription)
            }
        }
    }

    private func deleteTask(at indexPath: IndexPath) {
        let task = visibleTasks[indexPath.row]
        Task {
            do {
                try await APIService.shared.deleteTask(id: task.id)
                DeviceService.shared.cancelReminder(for: task.id)
                allTasks.removeAll { $0.id == task.id }
                applyFilters()
            } catch {
                showAlert(title: L("common.error"), message: error.localizedDescription)
            }
        }
    }

    // MARK: - UISearchResultsUpdating

    func updateSearchResults(for searchController: UISearchController) {
        applyFilters()
    }

    // MARK: - UITableViewDataSource

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        visibleTasks.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "TaskCell", for: indexPath)
        let task = visibleTasks[indexPath.row]

        var content = cell.defaultContentConfiguration()
        let quantityText = task.formattedQuantity()
        content.text = task.isCompleted ? "✓ \(task.title)" : "\(task.title) — \(quantityText)"

        let dateText = DateFormatter.localizedString(from: task.scheduledDate, dateStyle: .medium, timeStyle: .short)
        var metaParts: [String] = [dateText]
        if task.isDailyRecurring {
            metaParts.append(L("tasks.badge.daily"))
        }
        if task.reminderEnabled {
            metaParts.append(L("tasks.badge.reminder"))
        }
        let missed = task.missedDays()
        if task.isCompleted {
            metaParts.append(L("tasks.completedStatus"))
        } else if missed > 0 {
            metaParts.append(LF("tasks.missedFormat", missed))
        }
        if !task.details.isEmpty {
            metaParts.append(task.details)
        }

        content.secondaryText = metaParts.joined(separator: " • ")
        content.secondaryTextProperties.color = missed > 0 && !task.isCompleted ? .systemOrange : .secondaryLabel
        content.secondaryTextProperties.numberOfLines = 2
        cell.contentConfiguration = content
        cell.accessoryType = .detailDisclosureButton
        return cell
    }

    // MARK: - UITableViewDelegate

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        toggleComplete(at: indexPath)
    }

    func tableView(_ tableView: UITableView, accessoryButtonTappedForRowWith indexPath: IndexPath) {
        openEditor(for: visibleTasks[indexPath.row])
    }

    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let deleteAction = UIContextualAction(style: .destructive, title: L("common.delete")) { [weak self] _, _, done in
            self?.deleteTask(at: indexPath)
            done(true)
        }
        let task = visibleTasks[indexPath.row]
        let focusAction = UIContextualAction(style: .normal, title: L("tasks.focusAction")) { [weak self] _, _, done in
            DeviceService.shared.startFocusSession()
            self?.showAlert(title: L("tasks.focusTitle"), message: LF("tasks.focusMessage", task.title))
            done(true)
        }
        focusAction.backgroundColor = .systemIndigo
        return UISwipeActionsConfiguration(actions: [deleteAction, focusAction])
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
        present(alert, animated: true)
    }
}
