import TipPredicates
import Foundation

public protocol EventPredicateExpression<Output>: TipPredicates.PredicateExpression {}
extension TipPredicates.PredicateExpressions.Variable: EventPredicateExpression {}
extension TipPredicates.PredicateExpressions.Value: EventPredicateExpression {}
extension TipPredicates.PredicateExpressions.KeyPath: EventPredicateExpression where Root: EventPredicateExpression {}
extension TipPredicates.PredicateExpressions.Comparison: EventPredicateExpression
    where LHS: EventPredicateExpression, RHS: EventPredicateExpression {}

extension Tips {
    public struct EmptyDonation: Codable, Sendable {}
    public struct Event<Info: Codable & Sendable>: Identifiable, Sendable {
        public let id: String
        public struct Donation: Codable, Sendable {
            public let date: Date
            public let value: Info
        }
        public init(id: String) where Info == EmptyDonation { self.id = id }
        public var donations: [Donation] {
            Store.read("event." + id, default: [Donation]())
        }
        public func donate() async where Info == EmptyDonation {
            Store.update("event." + id, default: [Donation]()) {
                $0.append(Donation(date: Date(), value: EmptyDonation()))
            }
        }
    }
    public struct ParameterOption: Sendable {}
    public struct Parameter<Value: Codable & Sendable>: Identifiable, Sendable {
        public let id: String
        private let initial: Value
        public init<T>(_ owner: T.Type, _ name: String, _ value: Value, _ options: ParameterOption...) {
            id = String(reflecting: owner) + "." + name
            initial = value
        }
        public var wrappedValue: Value {
            get { Store.read("parameter." + id, default: initial) }
            set { Store.update("parameter." + id, default: initial) { $0 = newValue } }
        }
    }
    public struct Rule: @unchecked Sendable {
        private let evaluate: () throws -> Bool
        public init<T>(_ event: Event<T>, _ build: (TipPredicates.PredicateExpressions.Variable<Event<T>>) -> any EventPredicateExpression<Bool>) {
            let variable = TipPredicates.PredicateExpressions.Variable<Event<T>>()
            let expression = build(variable)
            evaluate = { try expression.evaluate(TipPredicates.PredicateBindings().binding(variable, to: event)) }
        }
        public init<T>(_ parameter: Parameter<T>, _ build: (TipPredicates.PredicateExpressions.Variable<T>) -> any TipPredicates.StandardPredicateExpression<Bool>) {
            let variable = TipPredicates.PredicateExpressions.Variable<T>()
            let expression = build(variable)
            evaluate = { try expression.evaluate(TipPredicates.PredicateBindings().binding(variable, to: parameter.wrappedValue)) }
        }
        public var isSatisfied: Bool { (try? evaluate()) == true }
    }
    @resultBuilder public struct RuleBuilder {
        public static func buildExpression(_ rules: [Rule]) -> [Rule] { rules }
        public static func buildExpression(_ rule: Rule) -> [Rule] { [rule] }
        public static func buildPartialBlock(first: [Rule]) -> [Rule] { first }
        public static func buildPartialBlock(accumulated: [Rule], next: [Rule]) -> [Rule] { accumulated + next }
    }
}
