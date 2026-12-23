// For apps on the PORTED SwiftUI (EncoreModern16). iOS 16 has no on-device translation session to hand to the
// action, so it is never run.
//
// Module _Translation_SwiftUI (module-abi-name).
import SwiftUI
import Translation

extension View {
    @available(iOS 18.0, macCatalyst 26.0, *)
    public func translationTask(_ configuration: TranslationSession.Configuration?,
                                action: @escaping (TranslationSession) async -> Void) -> some View {
        self
    }
}

extension View {
    /// The system translation popover (iOS 17.4). There is none to show, so the request is taken back.
    @available(iOS 17.4, *)
    nonisolated public func translationPresentation(isPresented: Binding<Bool>, text: String,
                                                    attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge = .top,
                                                    replacementAction: ((String) -> Void)? = nil) -> some View {
        onChange(of: isPresented.wrappedValue) { shown in
            if shown { DispatchQueue.main.async { isPresented.wrappedValue = false } }
        }
    }
}
