import SwiftUI
import Foundation

// iOS 16 has no image generation service. Keep the host view usable and
// finish explicit requests through cancellation without touching the input.
extension EnvironmentValues {
    public var supportsImagePlayground: Bool { false }
}

extension View {
    @MainActor public func imagePlaygroundSheet(
        isPresented: Binding<Bool>, concept: String, sourceImage: Image? = nil,
        onCompletion: @escaping (URL) -> Void, onCancellation: (() -> Void)? = nil
    ) -> some View {
        modifier(UnavailableSheet(isPresented: isPresented, onCancellation: onCancellation))
    }
}

private struct UnavailableSheet: ViewModifier {
    let isPresented: Binding<Bool>
    let onCancellation: (() -> Void)?

    func body(content: Content) -> some View {
        content.onAppear { cancelIfRequested() }
            .onChange(of: isPresented.wrappedValue) { requested in
                if requested { cancelIfRequested() }
            }
    }

    func cancelIfRequested() {
        guard isPresented.wrappedValue else { return }
        isPresented.wrappedValue = false
        onCancellation?()
    }
}
