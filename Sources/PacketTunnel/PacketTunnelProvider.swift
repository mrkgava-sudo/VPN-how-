import NetworkExtension

final class PacketTunnelProvider: NEPacketTunnelProvider {
    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        // Do not install default routes until the packetFlow <-> Xray SOCKS
        // adapter is implemented. Starting a tunnel without that bridge would
        // black-hole device traffic while falsely reporting a working VPN.
        completionHandler(PacketTunnelError.adapterNotInstalled)
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

private enum PacketTunnelError: LocalizedError {
    case adapterNotInstalled

    var errorDescription: String? {
        "Xray-core is included, but the iOS packetFlow-to-SOCKS adapter is not installed yet. VPN traffic has not been enabled."
    }
}
