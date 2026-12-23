import SwiftUI
import UIKit
import ImagePlayground

@main struct Client {
    @MainActor static func main() {
        let key = \EnvironmentValues.supportsImagePlayground
        precondition(!EnvironmentValues()[keyPath: key])
        for presented in [false, true] {
            let view = EmptyView().imagePlaygroundSheet(
                isPresented: .constant(presented), concept: "test", sourceImage: nil,
                onCompletion: { _ in fatalError("No generation on iOS 16") },
                onCancellation: { fatalError("An unmounted view should not cancel") })
            withExtendedLifetime(view) { precondition(MemoryLayout.size(ofValue: view) > 0) }
        }
        var requested = true
        var cancellations = 0
        let binding = Binding(get: { requested }, set: { requested = $0 })
        func content() -> some View {
            Color.red.frame(width: 80, height: 40)
                .imagePlaygroundSheet(isPresented: binding, concept: "test",
                    onCompletion: { _ in fatalError("Unexpected image") },
                    onCancellation: {
                        precondition(!requested)
                        cancellations += 1
                    })
        }
        let host = UIHostingController(rootView: content())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        func render() {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        render()
        guard !requested && cancellations == 1 else {
            print("Unexpected initial request", requested, cancellations)
            exit(1)
        }
        host.rootView = content()
        render()
        precondition(cancellations == 1)
        requested = true
        host.rootView = content()
        render()
        guard !requested && cancellations == 2 else {
            print("Unexpected second request", requested, cancellations)
            exit(2)
        }
        precondition(host.view.window === window)
        print("ImagePlayground unavailable, key path, initial and later cancellation passed")
    }
}
