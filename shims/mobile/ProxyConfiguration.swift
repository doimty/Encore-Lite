#if ENCORE_MOBILE && !ENCORE_MODERN
import Network

// Clients allocate this resilient value before deciding whether to use
// a proxy. Preserve the endpoint and TLS options without changing any
// connection or device-wide proxy settings.
public struct EncoreProxyConfiguration {
    let endpoint: NWEndpoint
    let tls: NWProtocolTLS.Options?
    public var allowFailover = false

    public init(httpCONNECTProxy endpoint: NWEndpoint, tlsOptions: NWProtocolTLS.Options?) {
        self.endpoint = endpoint
        self.tls = tlsOptions
    }
}
#endif
