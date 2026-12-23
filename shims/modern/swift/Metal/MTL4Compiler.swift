// Overlay gaps (docs/modern/overlay-gaps.md): MTL4Compiler.makeComputePipelineState(descriptor:...) (Metal 4).
//
// Compiled as EncoreMetalSeam with ABI name `Metal`. iOS 16 has no Metal 4: no MTL4Compiler object can exist, so the
// method is only reachable through a wrongly typed receiver and reports an unsupported feature.
import Foundation
import Metal

@available(iOS 26.0, macCatalyst 26.0, *)
extension MTL4Compiler {
    public func makeComputePipelineState(
        descriptor: MTL4ComputePipelineDescriptor,
        dynamicLinkingDescriptor: MTL4PipelineStageDynamicLinkingDescriptor? = nil,
        compilerTaskOptions: MTL4CompilerTaskOptions? = nil
    ) throws -> any MTLComputePipelineState {
        throw NSError(domain: NSCocoaErrorDomain, code: NSFeatureUnsupportedError,
                      userInfo: [NSLocalizedDescriptionKey: "Metal 4 is not available on iOS 16"])
    }
}
