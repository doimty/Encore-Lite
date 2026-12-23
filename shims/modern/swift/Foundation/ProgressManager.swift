// Foundation seam: ProgressManager / Subprogress (iOS 26) and NSProgress.subprogress(assigningCount:).
//
// swift-foundation 6.4.2's ProgressManager (4,500 lines) is built on Mutex, OrderedCollections, Apple's private
// CollectionsInternal and the NSProgress interop layer; none of that is available on iOS 16.  This is a compact
// implementation of the same public API and parent/child accounting:
//  * a manager has an optional total count (nil = indeterminate) and a completed count; assigned child managers contribute
//    `assignedCount * child.fraction` to their parent, so `fractionCompleted` of a tree is the weighted sum Apple documents;
//  * `Subprogress.start(totalCount:)` consumes the subprogress and returns the child manager;
//  * properties are Observation-visible (the class is @Observable, as Apple's is);
//  * `NSProgress.subprogress(assigningCount:)` returns a Subprogress whose child drives a child NSProgress of the receiver.
// The custom properties API (`ProgressManager.Properties`, `withProperties`), `ProgressReporter` and the cancellation/
// pause bridge are not implemented.
import Foundation
import Observation

@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
@Observable
public final class ProgressManager: @unchecked Sendable {
    @ObservationIgnored private var lock = os_unfair_lock()
    private struct Child { weak var manager: ProgressManager?; let assignedCount: Int }
    @ObservationIgnored private var _children: [Child] = []
    /// Units contributed by children that have been released (a released child counts as finished).
    @ObservationIgnored private var _releasedUnits: Double = 0
    /// A child keeps its parent alive (so progress of a tree stays reachable from any node), the parent only observes children.
    @ObservationIgnored fileprivate var _parent: ProgressManager?
    @ObservationIgnored fileprivate var _assignedToParent = 0
    @ObservationIgnored fileprivate var _onChange: (@Sendable (ProgressManager) -> Void)?

    private var _totalCount: Int?
    private var _completedCount: Int = 0
    private var _childRevision: Int = 0

    public init(totalCount: Int?) {
        self._totalCount = totalCount
    }

    private func locked<T>(_ body: () -> T) -> T {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        return body()
    }

    /// The total units of work, or nil if it is not known yet.
    public var totalCount: Int? {
        get { locked { _totalCount } }
        set {
            locked { _totalCount = newValue }
            changed()
        }
    }

    /// The units completed directly by this manager (children's contributions excluded).
    public var completedCount: Int {
        locked { _completedCount }
    }

    public var isIndeterminate: Bool { totalCount == nil }

    public var isFinished: Bool {
        guard let total = totalCount else { return false }
        return total == 0 || fractionCompleted >= 1
    }

    /// Fraction in 0...1 of the whole tree below (and including) this manager.
    public var fractionCompleted: Double {
        let (total, completed, children, released) = locked { (_totalCount, _completedCount, _children, _releasedUnits) }
        guard let total, total > 0 else { return 0 }
        var done = Double(completed) + released
        for child in children {
            if let manager = child.manager { done += Double(child.assignedCount) * manager.fractionCompleted }
        }
        return Swift.min(1, Swift.max(0, done / Double(total)))
    }

    public func complete(count: Int) {
        locked { _completedCount += count }
        changed()
    }

    public func subprogress(assigningCount portionOfParent: Int) -> Subprogress {
        Subprogress(parent: self, assignedCount: portionOfParent)
    }

    fileprivate func adopt(_ child: ProgressManager, assignedCount: Int) {
        locked { _children.append(Child(manager: child, assignedCount: assignedCount)) }
        child._parent = self
        child._assignedToParent = assignedCount
        changed()
    }

    deinit {
        if let parent = _parent { parent.childReleased(assignedCount: _assignedToParent) }
    }

    private func childReleased(assignedCount: Int) {
        locked {
            _releasedUnits += Double(assignedCount)
            _children.removeAll { $0.manager == nil }
        }
        changed()
    }

    fileprivate func changed() {
        locked { _childRevision &+= 1 }
        _onChange?(self)
        _parent?.changed()
    }
}

@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
public struct Subprogress: ~Copyable, Sendable {
    var parent: ProgressManager
    var assignedCount: Int

    init(parent: ProgressManager, assignedCount: Int) {
        self.parent = parent
        self.assignedCount = assignedCount
    }

    /// Instantiates a ProgressManager which is a child to the parent from which `self` is returned.
    public consuming func start(totalCount: Int?) -> ProgressManager {
        let child = ProgressManager(totalCount: totalCount)
        parent.adopt(child, assignedCount: assignedCount)
        return child
    }
}

@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
extension Progress {
    /// Returns a Subprogress whose child manager drives a child `Progress` of the receiver worth `count` units.
    public func subprogress(assigningCount count: Int) -> Subprogress {
        let bridge = ProgressManager(totalCount: count)
        let child = Progress(totalUnitCount: Int64(count), parent: self, pendingUnitCount: Int64(count))
        bridge._onChange = { manager in
            child.completedUnitCount = Int64((manager.fractionCompleted * Double(count)).rounded())
        }
        return bridge.subprogress(assigningCount: count)
    }
}
