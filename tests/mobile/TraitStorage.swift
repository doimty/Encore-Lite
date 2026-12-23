import Foundation

@main struct TraitStorageTest {
    static func main() {
        for _ in 0..<512 {
            weak var saved: _EncoreTraitOverridesStorage?
            weak var replacement: _EncoreTraitOverridesStorage?
            autoreleasepool {
                let owner = NSObject()
                autoreleasepool {
                    let state = _encGetOrCreateStorage(for: owner)
                    state.values[ObjectIdentifier(NSString.self)] = 19
                    saved = state
                }
                for _ in 0..<16 {
                    autoreleasepool {
                        let current = _encGetOrCreateStorage(for: owner)
                        precondition(current === saved)
                        precondition(current.values[ObjectIdentifier(NSString.self)] as? Int == 19)
                    }
                }
                autoreleasepool {
                    let next = _EncoreTraitOverridesStorage()
                    replacement = next
                    _encSetStorage(next, for: owner)
                }
                precondition(saved == nil)
                precondition(_encGetOrCreateStorage(for: owner) === replacement)
            }
            precondition(replacement == nil)
        }
        print("512 storage lifetimes, 8192 repeated reads passed")
    }
}
