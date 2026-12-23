// Foundation seam: JSONDecoder/JSONEncoder/PropertyListDecoder/PropertyListEncoder `...configuration:` entry points.
//
// iOS 17 added `decode(_:from:configuration:)` / `encode(_:configuration:)` as overridable members of the open
// coder classes; iOS 27 SwiftUI calls their *dispatch thunks* (`...FTj`).  iOS 16 has neither the method nor a
// vtable slot, and nothing can override a method that does not exist there, so the thunk is a plain final method
// with the same calling convention.  The symbol names are forced with @_silgen_name (the seam's own mangling
// would have produced the same text apart from the `Tj` suffix).  Semantics are those of swift-foundation: the
// top-level value is decoded/encoded with T.init(from:configuration:) / encode(to:configuration:).
import Foundation

private enum SeamCodingKey {
    static let decodingConfiguration = CodingUserInfoKey(rawValue: "com.encore.foundation.decodingConfiguration")!
}

private struct DecodingAdapter<T: DecodableWithConfiguration>: Decodable {
    let value: T
    init(from decoder: any Decoder) throws {
        guard let configuration = decoder.userInfo[SeamCodingKey.decodingConfiguration] as? T.DecodingConfiguration else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Missing decoding configuration"))
        }
        value = try T(from: decoder, configuration: configuration)
    }
}

private struct EncodingAdapter<T: EncodableWithConfiguration>: Encodable {
    let value: T
    let configuration: T.EncodingConfiguration
    func encode(to encoder: any Encoder) throws {
        try value.encode(to: encoder, configuration: configuration)
    }
}

extension JSONDecoder {
    @_silgen_name("$s10Foundation11JSONDecoderC6decode_4from13configurationxxm_AA4DataV21DecodingConfigurationQztKAA013DecodableWithH0RzlFTj")
    public final func _encore_decode<T: DecodableWithConfiguration>(
        _ type: T.Type, from data: Data, configuration: T.DecodingConfiguration
    ) throws -> T {
        let saved = userInfo
        userInfo[SeamCodingKey.decodingConfiguration] = configuration
        defer { userInfo = saved }
        return try decode(DecodingAdapter<T>.self, from: data).value
    }
}

extension JSONEncoder {
    @_silgen_name("$s10Foundation11JSONEncoderC6encode_13configurationAA4DataVx_21EncodingConfigurationQztKAA013EncodableWithG0RzlFTj")
    public final func _encore_encode<T: EncodableWithConfiguration>(
        _ value: T, configuration: T.EncodingConfiguration
    ) throws -> Data {
        try encode(EncodingAdapter(value: value, configuration: configuration))
    }
}

extension JSONDecoder {
    // `decode(_:from:configuration:)` taking a DecodingConfigurationProviding type: the configuration is the provider's.
    @_silgen_name("$s10Foundation11JSONDecoderC6decode_4from13configurationxxm_AA4DataVq_mtKAA26DecodableWithConfigurationRzAA08DecodingI9ProvidingR_0jI0Qy_AKRtzr0_lFTj")
    public final func _encore_decode<T: DecodableWithConfiguration, C: DecodingConfigurationProviding>(
        _ type: T.Type, from data: Data, configuration: C.Type
    ) throws -> T where T.DecodingConfiguration == C.DecodingConfiguration {
        try _encore_decode(type, from: data, configuration: C.decodingConfiguration)
    }
}

extension JSONEncoder {
    @_silgen_name("$s10Foundation11JSONEncoderC6encode_13configurationAA4DataVx_q_mtKAA26EncodableWithConfigurationRzAA08EncodingH9ProvidingR_0iH0Qy_AJRtzr0_lFTj")
    public final func _encore_encode<T: EncodableWithConfiguration, C: EncodingConfigurationProviding>(
        _ value: T, configuration: C.Type
    ) throws -> Data where T.EncodingConfiguration == C.EncodingConfiguration {
        try _encore_encode(value, configuration: C.encodingConfiguration)
    }
}

extension PropertyListDecoder {
    @_silgen_name("$s10Foundation19PropertyListDecoderC6decode_4from13configurationxxm_AA4DataV21DecodingConfigurationQztKAA013DecodableWithJ0RzlFTj")
    public final func _encore_decode<T: DecodableWithConfiguration>(
        _ type: T.Type, from data: Data, configuration: T.DecodingConfiguration
    ) throws -> T {
        let saved = userInfo
        userInfo[SeamCodingKey.decodingConfiguration] = configuration
        defer { userInfo = saved }
        return try decode(DecodingAdapter<T>.self, from: data).value
    }
}

extension PropertyListEncoder {
    @_silgen_name("$s10Foundation19PropertyListEncoderC6encode_13configurationAA4DataVx_21EncodingConfigurationQztKAA013EncodableWithI0RzlFTj")
    public final func _encore_encode<T: EncodableWithConfiguration>(
        _ value: T, configuration: T.EncodingConfiguration
    ) throws -> Data {
        try encode(EncodingAdapter(value: value, configuration: configuration))
    }
}
