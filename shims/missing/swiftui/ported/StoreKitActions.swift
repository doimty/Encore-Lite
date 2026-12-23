// For apps on the PORTED SwiftUI (EncoreModern16). iOS 16's own _StoreKit_SwiftUI has these, but it extends
// iOS 16's SwiftUI, whose View and EnvironmentValues are not the ported ones.
//
// Module _StoreKit_SwiftUI (module-abi-name).
import StoreKit
import SwiftUI
import UIKit

@MainActor private func encoreScene() -> UIWindowScene? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
}

@available(iOS 16.0, *)
public struct RequestReviewAction {
    public func callAsFunction() {
        Task { @MainActor in
            if let scene = encoreScene() { SKStoreReviewController.requestReview(in: scene) }
        }
    }
}

@available(iOS 16.0, *)
public struct DisplayMessageAction {
    @MainActor public func callAsFunction(_ message: StoreKit.Message) throws {
        if let scene = encoreScene() { try message.display(in: scene) }
    }
}

extension EnvironmentValues {
    @available(iOS 16.0, *)
    public var displayStoreKitMessage: DisplayMessageAction { DisplayMessageAction() }

    @available(iOS 16.0, *)
    public var requestReview: RequestReviewAction { RequestReviewAction() }
}

extension View {
    @available(iOS 15.0, *)
    public func manageSubscriptionsSheet(isPresented: Binding<Bool>) -> some View {
        onChange(of: isPresented.wrappedValue) { shown in
            guard shown else { return }
            Task { @MainActor in
                if let scene = encoreScene() { try? await AppStore.showManageSubscriptions(in: scene) }
                isPresented.wrappedValue = false
            }
        }
    }

    // StoreKit does not report when the redemption sheet closes: completion says it was presented.
    @available(iOS 16.0, *)
    nonisolated public func offerCodeRedemption(isPresented: Binding<Bool>,
                                    onCompletion: @escaping @MainActor (Result<Void, any Error>) -> Void) -> some View {
        onChange(of: isPresented.wrappedValue) { shown in
            guard shown else { return }
            Task { @MainActor in
                isPresented.wrappedValue = false
                let present = NSSelectorFromString("presentCodeRedemptionSheet")
                let queue = SKPaymentQueue.default()
                if queue.responds(to: present) {
                    queue.perform(present)
                    onCompletion(.success(()))
                } else {
                    onCompletion(.failure(StoreKitError.notAvailableInStorefront))
                }
            }
        }
    }
}
