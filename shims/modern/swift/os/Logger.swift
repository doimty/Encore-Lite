// Overlay gaps (docs/modern/overlay-gaps.md): os.Logger.disabled and Logger.isEnabled(type:) (iOS 18).
//
// Compiled as EncoreosSeam with ABI name `os` (scripts/build_modern_compat.py, ABI_SEAMS). Members added to the existing
// struct from another module cannot be mangled like members of the real module, so both names are forced.
import os

extension Logger {
    // static var disabled: Logger -- a logger whose messages are dropped (OSLog.disabled).
    @_silgen_name("$s2os6LoggerV8disabledACvgZ")
    public static func _encore_disabled() -> Logger {
        Logger(OSLog.disabled)
    }

    // func isEnabled(type: OSLogType) -> Bool. iOS 16's Logger is one stored OSLog; its `logObject` is internal, so
    // the struct is reinterpreted as that object (checked by size). Unknown layout: report "enabled", the old behaviour.
    @_silgen_name("$s2os6LoggerV9isEnabled4typeSbSo0a5_log_E2_ta_tF")
    public func _encore_isEnabled(type: OSLogType) -> Bool {
        guard MemoryLayout<Logger>.size == MemoryLayout<OSLog>.size else { return true }
        return unsafeBitCast(self, to: OSLog.self).isEnabled(type: type)
    }
}
