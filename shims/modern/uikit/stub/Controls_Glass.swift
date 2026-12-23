// Stand-in for SwiftUICore's `_Glass` (module SwiftUI via -module-abi-name). It appears only as the parameter
// of `UIBarButtonItem._overrideGlass` in Controls_Bars.swift, where it is treated as an opaque value. Never linked.
public struct _Glass {
    public init() {}
}
