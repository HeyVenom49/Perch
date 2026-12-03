import CoreSpotlight
import UniformTypeIdentifiers
import PerchCore

/// Keeps open tasks searchable in Spotlight. Done and deleted tasks are removed.
@MainActor @Observable final class SpotlightIndexer {
    static let domain = "local.perch.tasks"
    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "spotlight.enabled")
            enabled ? rebuildAll() : clear()
        }
    }

    @ObservationIgnored private let store: PlannerStore
    @ObservationIgnored private var debounce: DispatchWorkItem?
    @ObservationIgnored private var indexed: [SpotlightItem]

    init(store: PlannerStore) {
        self.store = store
        enabled = UserDefaults.standard.object(forKey: "spotlight.enabled") as? Bool ?? true
        indexed = (UserDefaults.standard.data(forKey: "spotlight.items"))
            .flatMap { try? JSONDecoder().decode([SpotlightItem].self, from: $0) } ?? []
        observe()
        if enabled { rebuildAll() }
    }

    private func observe() {
        withObservationTracking { _ = store.data.tasks; _ = store.dayToken } onChange: { [weak self] in   // midnight relabels "Today"
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.schedule(); self?.observe() } }
        }
    }

    private func schedule() {
        guard enabled else { return }
        debounce?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.reindex() } }
        debounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    /// Full reconcile (launch and re-enable): wipe Perch's domain, then index every open task.
    /// Recovers from a lost record, a failed delete, or Spotlight rebuilding its index.
    private func rebuildAll() {
        guard enabled else { return }
        debounce?.cancel()
        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers: [Self.domain]) { @Sendable _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { [weak self] in
                    guard let self, self.enabled else { return }
                    self.indexed = []
                    self.reindex()
                }
            }
        }
    }

    private func reindex() {
        guard enabled else { return }
        let wanted = SpotlightPlan.items(for: store.data.tasks, today: store.today)
        let (upsert, delete) = SpotlightPlan.diff(old: indexed, new: wanted)
        guard !upsert.isEmpty || !delete.isEmpty else { return }
        let index = CSSearchableIndex.default()
        if !upsert.isEmpty {
            let items = upsert.map { i -> CSSearchableItem in
                let attrs = CSSearchableItemAttributeSet(contentType: .text)
                attrs.title = i.title
                attrs.contentDescription = "Perch task · \(i.detail)"
                attrs.keywords = ["Perch", "task", "todo"]
                return CSSearchableItem(uniqueIdentifier: i.id, domainIdentifier: Self.domain, attributeSet: attrs)
            }
            index.indexSearchableItems(items) { @Sendable err in if let err { NSLog("Perch Spotlight index: \(err)") } }
        }
        if !delete.isEmpty {
            index.deleteSearchableItems(withIdentifiers: delete) { @Sendable err in
                if let err { NSLog("Perch Spotlight delete: \(err)") }
            }
        }
        indexed = wanted
        UserDefaults.standard.set(try? JSONEncoder().encode(wanted), forKey: "spotlight.items")
    }

    private func clear() {
        debounce?.cancel()   // a pending update must not re-index after turning off
        CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [Self.domain]) { @Sendable _ in }
        indexed = []
        UserDefaults.standard.removeObject(forKey: "spotlight.items")
    }
}
