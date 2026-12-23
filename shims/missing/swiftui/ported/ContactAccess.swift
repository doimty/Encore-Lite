// For apps on the PORTED SwiftUI (EncoreModern16). iOS 16 has no limited contact access, so there is nothing to
// add: the picker reports that the user granted no further contacts.
//
// Module ContactsUI (module-abi-name).
import SwiftUI

extension View {
    @available(iOS 18.0, *)
    public func contactAccessPicker(isPresented: Binding<Bool>,
                                    completionHandler: @escaping ([String]) -> ()) -> some View {
        onChange(of: isPresented.wrappedValue) { shown in
            guard shown else { return }
            DispatchQueue.main.async {
                isPresented.wrappedValue = false
                completionHandler([])
            }
        }
    }
}
