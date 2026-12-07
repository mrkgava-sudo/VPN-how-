import Foundation

enum XrayConfigurationError: LocalizedError {
    case unsupportedProtocol(String)
    case invalidShareLink(String)
    case missingCredential(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedProtocol(let value):
            return "Xray-how пока не умеет преобразовать протокол \(value) в конфигурацию."
        case .invalidShareLink(let value):
            return "Некорректная ссылка профиля: \(value)"
        case .missingCredential(let value):
            return "В ссылке профиля отсутствует обязательное поле: \(value)"
        }
    }
}

/// Converts imported share links into Xray JSON. This creates a local SOCKS
/// inbound for a future packetFlow adapter; it does not itself route iOS traffic.
enum XrayConfigurationBuilder {
    static func makeConfiguration(for profile: ServerProfile, localSocksPort: Int = 10808) throws -> Data {
        guard (1024...65535).contains(localSocksPort) else {
            throw XrayConfigurationError.invalidShareLink("локальный SOCKS-порт")
        }

        let outbound = try makeOutbound(profile)
        let config: [String: Any] = [
            "log": ["loglevel": "warning"],
            "inbounds": [[
                "tag": "local-socks",
                "listen": "127.0.0.1",
                "port": localSocksPort,
                "protocol": "socks",
                "settings": ["auth": "noauth", "udp": true]
            ]],
            "outbounds": [
                outbound,
                ["tag": "direct", "protocol": "freedom"],
                ["tag": "block", "protocol": "blackhole"]
            ],
            "routing": [
                "domainStrategy": "AsIs",
                "rules": [[
                    "type": "field",
                    "inboundTag": ["local-socks"],
                    "outboundTag": "proxy"
                ]]
            ]
        ]

        return try JSONSerialization.data(withJSONObject: config, options: [.sortedKeys])
    }

    private static func makeOutbound(_ profile: ServerProfile) throws -> [String: Any] {
        if profile.protocolType == .vmess {
            return try vmessOutbound(profile.rawConfiguration)
        }

        guard let components = URLComponents(string: profile.rawConfiguration),
              let host = components.host,
              let port = components.port else {
            throw XrayConfigurationError.invalidShareLink(profile.name)
        }

        let query = Dictionary(
            (components.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") },
            uniquingKeysWith: { first, _ in first }
        )
        let user = components.user?.removingPercentEncoding ?? ""
        let password = components.password?.removingPercentEncoding ?? ""

        switch profile.protocolType {
        case .vless:
            guard !user.isEmpty else { throw XrayConfigurationError.missingCredential("UUID") }
            var vlessSettings: [String: Any] = [
                "address": host,
                "port": port,
                "id": user,
                "encryption": query["encryption"] ?? "none"
            ]
            if let flow = query["flow"], !flow.isEmpty { vlessSettings["flow"] = flow }
            return [
                "tag": "proxy",
                "protocol": "vless",
                "settings": vlessSettings,
                "streamSettings": streamSettings(query: query)
            ]

        case .vmess:
            throw XrayConfigurationError.invalidShareLink("VMess")

        case .trojan:
            guard !user.isEmpty || !password.isEmpty else {
                throw XrayConfigurationError.missingCredential("пароль Trojan")
            }
            return [
                "tag": "proxy",
                "protocol": "trojan",
                "settings": [
                    "address": host,
                    "port": port,
                    "password": user.isEmpty ? password : user
                ],
                "streamSettings": streamSettings(query: query)
            ]

        case .shadowsocks:
            let decodedUser = decodeBase64Text(user)
            let credential = decodedUser ?? user
            let parts: [String]
            if !password.isEmpty {
                parts = [credential, password]
            } else {
                parts = credential.split(separator: ":", maxSplits: 1).map(String.init)
            }
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
                throw XrayConfigurationError.missingCredential("метод и пароль Shadowsocks")
            }
            return [
                "tag": "proxy",
                "protocol": "shadowsocks",
                "settings": [
                    "address": host,
                    "port": port,
                    "method": parts[0],
                    "password": parts[1]
                ]
            ]

        case .hysteria2:
            guard !user.isEmpty || !password.isEmpty else {
                throw XrayConfigurationError.missingCredential("пароль Hysteria2")
            }
            let auth = user.isEmpty ? password : user
            var hysteriaSettings: [String: Any] = ["version": 2, "auth": auth]
            if let obfs = query["obfs"], !obfs.isEmpty {
                hysteriaSettings["obfs"] = obfs
            }
            if let obfsPassword = query["obfs-password"], !obfsPassword.isEmpty {
                hysteriaSettings["obfsPassword"] = obfsPassword
            }
            var tls: [String: Any] = ["alpn": ["h3"]]
            if let sni = query["sni"], !sni.isEmpty { tls["serverName"] = sni }
            if query["insecure"] == "1" || query["insecure"] == "true" { tls["allowInsecure"] = true }
            return [
                "tag": "proxy",
                "protocol": "hysteria",
                "settings": ["version": 2, "address": host, "port": port],
                "streamSettings": [
                    "method": "hysteria",
                    "security": "tls",
                    "tlsSettings": tls,
                    "hysteriaSettings": hysteriaSettings
                ]
            ]

        case .socks5:
            var settings: [String: Any] = ["address": host, "port": port]
            if !user.isEmpty {
                settings["user"] = user
                settings["pass"] = password
            }
            return [
                "tag": "proxy",
                "protocol": "socks",
                "settings": settings
            ]

        default:
            throw XrayConfigurationError.unsupportedProtocol(profile.protocolType.title)
        }
    }

    private static func decodeBase64Text(_ value: String) -> String? {
        let normalized = value.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padded = normalized + String(repeating: "=", count: (4 - normalized.count % 4) % 4)
        guard let data = Data(base64Encoded: padded) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func vmessOutbound(_ raw: String) throws -> [String: Any] {
        let payload = String(raw.dropFirst("vmess://".count))
        let normalized = payload.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padded = normalized + String(repeating: "=", count: (4 - normalized.count % 4) % 4)
        guard let data = Data(base64Encoded: padded),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let host = object["add"] as? String,
              let id = object["id"] as? String else {
            throw XrayConfigurationError.invalidShareLink("VMess")
        }

        let port = Int(String(describing: object["port"] ?? "443")) ?? 443
        guard (1...65535).contains(port) else {
            throw XrayConfigurationError.invalidShareLink("VMess port")
        }
        let network = (object["net"] as? String ?? "tcp").lowercased()
        let method: String
        switch network {
        case "ws", "websocket": method = "websocket"
        case "grpc": method = "grpc"
        case "httpupgrade": method = "httpupgrade"
        case "xhttp": method = "xhttp"
        case "kcp", "mkcp": method = "mkcp"
        default: method = "raw"
        }
        let tls = (object["tls"] as? String ?? "").lowercased()
        let sni = (object["sni"] as? String) ?? (object["host"] as? String) ?? host
        let path = (object["path"] as? String) ?? "/"

        var stream: [String: Any] = ["method": method]
        if tls == "tls" {
            stream["security"] = "tls"
            stream["tlsSettings"] = ["serverName": sni]
        } else {
            stream["security"] = "none"
        }

        if method == "websocket" {
            stream["wsSettings"] = ["path": path, "headers": ["Host": (object["host"] as? String) ?? sni]]
        } else if method == "grpc" {
            stream["grpcSettings"] = ["serviceName": path]
        }

        return [
            "tag": "proxy",
            "protocol": "vmess",
            "settings": [
                "address": host,
                "port": port,
                "id": id,
                "security": (object["scy"] as? String) ?? "auto"
            ],
            "streamSettings": stream
        ]
    }

    private static func streamSettings(query: [String: String]) -> [String: Any] {
        let requestedNetwork = (query["type"] ?? query["network"] ?? "tcp").lowercased()
        let method: String
        switch requestedNetwork {
        case "ws", "websocket": method = "websocket"
        case "grpc": method = "grpc"
        case "httpupgrade": method = "httpupgrade"
        case "xhttp": method = "xhttp"
        case "kcp", "mkcp": method = "mkcp"
        default: method = "raw"
        }
        let security = query["security"] ?? "none"
        var stream: [String: Any] = ["method": method, "security": security]

        if security == "tls" {
            var tls: [String: Any] = [:]
            if let sni = query["sni"], !sni.isEmpty { tls["serverName"] = sni }
            if let alpn = query["alpn"], !alpn.isEmpty { tls["alpn"] = alpn.split(separator: ",").map(String.init) }
            stream["tlsSettings"] = tls
        } else if security == "reality" {
            var reality: [String: Any] = [:]
            if let sni = query["sni"], !sni.isEmpty { reality["serverName"] = sni }
            if let key = query["pbk"], !key.isEmpty { reality["publicKey"] = key }
            if let sid = query["sid"], !sid.isEmpty { reality["shortId"] = sid }
            reality["fingerprint"] = query["fp"] ?? "chrome"
            stream["realitySettings"] = reality
        }

        if method == "websocket" {
            var ws: [String: Any] = [:]
            if let path = query["path"], !path.isEmpty { ws["path"] = path }
            if let host = query["host"], !host.isEmpty { ws["headers"] = ["Host": host] }
            stream["wsSettings"] = ws
        } else if method == "grpc" {
            stream["grpcSettings"] = ["serviceName": query["servicename"] ?? query["serviceName"] ?? ""]
        } else if method == "httpupgrade" {
            stream["httpupgradeSettings"] = [
                "path": query["path"] ?? "/",
                "host": query["host"] ?? ""
            ]
        } else if method == "xhttp" {
            stream["xhttpSettings"] = [
                "path": query["path"] ?? "/",
                "host": query["host"] ?? ""
            ]
        }

        return stream
    }
}
