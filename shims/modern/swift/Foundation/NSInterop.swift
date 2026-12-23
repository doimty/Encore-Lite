// Foundation seam: NSSortDescriptor(SortDescriptor) and NSPredicate(Predicate) (iOS 17).
//
// Apple builds both on private Foundation API: NSPredicate(Predicate) is a 600-line structural converter to NSExpression
// trees (swift-foundation Predicate/NSPredicateConversion.swift) that needs `Foundation_Private` and the in-place
// `init(existing:)` of class clusters.  Here:
//  * NSSortDescriptor(SortDescriptor) is faithful for the cases Apple supports: the descriptor's key path must be an
//    Objective-C key path (`_kvcKeyPathString`), its order maps to `ascending`, and String.StandardComparator maps to the
//    matching comparison selector;
//  * NSPredicate(Predicate) returns a block predicate that evaluates the Swift predicate itself.  Evaluating (filtering
//    arrays, `evaluate(with:)`) gives Apple's result; a store that needs to translate the predicate (SQLite-backed Core Data
//    fetches) cannot, because block predicates are opaque to it.
import Foundation

@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
extension NSPredicate {
    public convenience init?<Input: NSObject>(_ predicate: Predicate<Input>) {
        self.init(block: { object, _ in
            guard let input = object as? Input else { return false }
            return (try? predicate.evaluate(input)) ?? false
        })
    }
}

extension NSSortDescriptor {
    public convenience init<Compared: NSObject>(_ descriptor: SortDescriptor<Compared>) {
        var keyPathString: String?
        for child in Mirror(reflecting: descriptor).children {
            if let keyPath = child.value as? AnyKeyPath, let key = keyPath._kvcKeyPathString {
                keyPathString = key
                break
            }
            // Optional key path storage.
            if let keyPath = child.value as? AnyKeyPath? , let key = keyPath?._kvcKeyPathString {
                keyPathString = key
                break
            }
        }
        let ascending = descriptor.order == .forward
        var selector = #selector(NSString.compare(_:))
        if let comparator = Mirror(reflecting: descriptor).children.first(where: { $0.label == "comparator" })?.value {
            if let standard = comparator as? String.StandardComparator {
                if standard == .localizedStandard { selector = #selector(NSString.localizedStandardCompare(_:)) }
                else if standard == .localized { selector = #selector(NSString.localizedCompare(_:)) }
            }
        }
        self.init(key: keyPathString, ascending: ascending, selector: selector)
    }
}
