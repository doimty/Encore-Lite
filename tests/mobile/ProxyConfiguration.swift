import Network

// Construct and copy resilient SDK values without opening a connection.
@main struct ProxyValues {
    static func main() {
        for i in 0..<128 {
            let options: NWProtocolTLS.Options? = i.isMultiple(of: 2) ? .init() : nil
            let value = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "localhost", port: 8080),
                                           tlsOptions: options)
            var copies = [value, value]
            copies[1].allowFailover = true
            precondition(!copies[0].allowFailover && copies[1].allowFailover)
        }
        print("128 HTTP CONNECT proxy value and copy checks passed")
    }
}
