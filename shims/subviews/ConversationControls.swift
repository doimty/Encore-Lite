import SwiftUI
import UIKit

// Observe the search environment inside the native iOS 16 search hierarchy.
// The system still owns the text field, keyboard and cancel button.
private struct SearchActivity: View {
    @Binding var presented: Bool
    @Environment(\.isSearching) private var active
    @Environment(\.dismissSearch) private var dismissSearch

    var body: some View {
        Color.clear.onChange(of: active) { value in
            if presented != value { presented = value }
        }.onChange(of: presented) { value in
            if !value && active { dismissSearch() }
        }
    }
}

extension View {
    @_silgen_name("$s7SwiftUI4ViewPAAE10searchable4text11isPresented9placement6promptQrAA7BindingVySSG_AJySbGAA20SearchFieldPlacementVAA4TextVSgtF")
    public func encoreSearch(text: Binding<String>, isPresented: Binding<Bool>,
                             placement: SearchFieldPlacement, prompt: Text?) -> some View {
        background(SearchActivity(presented: isPresented).allowsHitTesting(false))
            .searchable(text: text, placement: placement, prompt: prompt)
    }
}

public struct SearchUnavailableContent {
    public struct Label: View {
        let query: String
        public var body: some View {
            VStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.largeTitle).foregroundColor(.secondary)
                if query.isEmpty { Text("No Results") }
                else { Text("No Results for “\(query)”") }
            }
        }
    }
    public struct Description: View {
        public var body: some View { Text("Try a different search.") }
    }
    public struct Actions: View {
        public var body: some View { EmptyView() }
    }
}

extension ContentUnavailableView where Label == SearchUnavailableContent.Label,
        Description == SearchUnavailableContent.Description, Actions == SearchUnavailableContent.Actions {
    @_silgen_name("$s7SwiftUI22ContentUnavailableViewVA2A06SearchdC0V5LabelVRszAE11DescriptionVRs_AE7ActionsVRs0_rlE6search4textACyAgiKGSS_tFZ")
    public static func search(text: String) -> Self {
        Self(label: { Label(query: text) }, description: { Description() }, actions: { Actions() })
    }
}

public struct IsSelectionEnabledTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { true }
}

// IDs are resolved inside the nearest ScrollViewReader. Programmatic
// scrolling never replaces the app's own scroll view delegate.
extension View {
    @_silgen_name("$s7SwiftUI4ViewPAAE14scrollPosition2id6anchorQrAA7BindingVyqd__SgG_AA9UnitPointVSgtSHRd__lF")
    public func encoreScrollID<ID: Hashable>(id: Binding<ID?>, anchor: UnitPoint?) -> some View {
        ScrollViewReader { proxy in
            self.onAppear {
                if let target = id.wrappedValue { proxy.scrollTo(target, anchor: anchor) }
            }.onChange(of: id.wrappedValue) { target in
                if let target { proxy.scrollTo(target, anchor: anchor) }
            }
        }
    }
}
