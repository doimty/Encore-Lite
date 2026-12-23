// iOS 17's manageSubscriptionsSheet(isPresented:subscriptionGroupID:). iOS 16 shows the whole subscription list,
// which includes the group.
//
// Module _StoreKit_SwiftUI (module-abi-name).
import StoreKit
import SwiftUI
import UIKit

extension View {
    @available(iOS 17.0, *)
    public func manageSubscriptionsSheet(isPresented: Binding<Bool>, subscriptionGroupID: String) -> some View {
        onChange(of: isPresented.wrappedValue) { shown in
            guard shown else { return }
            Task { @MainActor in
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                if let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first {
                    try? await AppStore.showManageSubscriptions(in: scene)
                }
                isPresented.wrappedValue = false
            }
        }
    }
}
