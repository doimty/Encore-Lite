import SwiftUI

// The old Section metadata is three fields wide. Calling the new constructor
// against that metadata would write the binding beyond the result buffer.
private typealias Expanded = Section<EmptyView, Text, EmptyView>

@inline(never)
private func storedSize<T>(_ type: T.Type) -> Int { MemoryLayout<T>.size }

@main struct SectionClient {
    @MainActor static func main() {
        let fields = (EmptyView(), Text(verbatim: "Sample"), EmptyView(), Optional(Binding.constant(true)))
        let width = MemoryLayout.size(ofValue: fields)
        let size = storedSize(Expanded.self)
        guard size == width else {
            print("Mismatched Section storage", size, "expected", width)
            exit(2)
        }
        for index in 0..<128 {
            let value = Section(isExpanded: .constant(index.isMultiple(of: 2))) {
                Text(verbatim: String(index))
            } header: {
                EmptyView()
            }
            withExtendedLifetime(AnyView(value)) {}
        }
        print("Section passed 128 alternating expansion and View erasure cycles with", size, "bytes")
    }
}
