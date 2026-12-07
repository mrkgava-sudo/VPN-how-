import NetworkExtension
import Darwin
import Bridge

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private var xrayStarted = false

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard
            let tunnelProtocol = protocolConfiguration as? NETunnelProviderProtocol,
            let providerConfig = tunnelProtocol.providerConfiguration,
            let xrayConfig = providerConfig["xrayConfig"] as? String,
            !xrayConfig.isEmpty
        else {
            completionHandler(TunnelError.missingConfiguration)
            return
        }

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.0.0"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4

        let ipv6 = NEIPv6Settings(addresses: ["fd00:198:18::1"], networkPrefixLengths: [64])
        ipv6.includedRoutes = [NEIPv6Route.default()]
        settings.ipv6Settings = ipv6

        let dns = NEDNSSettings(servers: ["1.1.1.1", "1.0.0.1"])
        dns.matchDomains = [""]
        settings.dnsSettings = dns
        settings.mtu = 1500

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else {
                completionHandler(TunnelError.providerReleased)
                return
            }
            if let error {
                completionHandler(error)
                return
            }

            guard let tunFD = Self.findUtunFileDescriptor() else {
                completionHandler(TunnelError.utunNotFound)
                return
            }

            var bridgeError: NSError?
            BridgeStart(xrayConfig, Int(tunFD), &bridgeError)
            if let bridgeError {
                completionHandler(bridgeError)
                return
            }

            self.xrayStarted = true
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        if xrayStarted {
            var bridgeError: NSError?
            BridgeStop(&bridgeError)
            xrayStarted = false
        }
        completionHandler()
    }

    private static func findUtunFileDescriptor() -> Int32? {
        for descriptor in 0...1024 {
            var interfaceName = [CChar](repeating: 0, count: Int(IFNAMSIZ))
            var length = socklen_t(interfaceName.count)
            let result = interfaceName.withUnsafeMutableBufferPointer { buffer in
                getsockopt(Int32(descriptor), 2, 2, buffer.baseAddress, &length)
            }
            if result == 0 {
                let name = String(cString: interfaceName)
                if name.hasPrefix("utun") {
                    return Int32(descriptor)
                }
            }
        }
        return nil
    }
}

private enum TunnelError: LocalizedError {
    case missingConfiguration
    case providerReleased
    case utunNotFound

    var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            return "Не передана конфигурация Xray."
        case .providerReleased:
            return "VPN-провайдер был остановлен."
        case .utunNotFound:
            return "iOS не предоставила utun-интерфейс."
        }
    }
}
