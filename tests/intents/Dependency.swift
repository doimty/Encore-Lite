import Foundation
import AppIntents

private struct ExampleIntent: AppIntent {
    static var title: LocalizedStringResource { "Example" }
    @Parameter(title: "Name") var name: String
    func perform() async throws -> some IntentResult { .result() }
}

@main struct DependencyClient {
    static func main() {
        for _ in 0..<64 {
            let value = IntentParameterDependency<ExampleIntent>(\.$name)
            precondition(value.wrappedValue == nil)
        }
        print("IntentParameterDependency returned no projection outside a resolver")
    }
}
