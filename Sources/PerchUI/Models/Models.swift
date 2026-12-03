import Foundation

/// A task as the UI shows it.
public struct TaskRowModel: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var time: String?
    public var carried: Bool
    public var done: Bool
    public init(id: UUID = UUID(), title: String, time: String? = nil, carried: Bool = false, done: Bool = false) {
        self.id = id; self.title = title; self.time = time; self.carried = carried; self.done = done
    }
}
