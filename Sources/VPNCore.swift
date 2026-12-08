import Foundation
import Combine

enum VPNProtocol: String, Codable, CaseIterable {
    case vless, vmess, trojan, shadowsocks, hysteria2, socks5, wireguard, unknown

    var title: String {
        switch self {
        case .vless: return "VLESS"
        case .vmess: return "VMess"
        case .trojan: return "Trojan"
        case .shadowsocks: return "Shadowsocks"
        case .hysteria2: return "Hysteria2"
        case .socks5: return "SOCKS5"
        case .wireguard: return "WireGuard"
        case .unknown: return "Неизвестно"
        }
    }
}

struct ServerProfile: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var host: String
    var port: Int
    var protocolType: VPNProtocol
    var source: String
    var rawConfiguration: String

    var locationLabel: String {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? host : value
    }
}

enum SubscriptionError: LocalizedError {
    case invalidURL
    case httpsRequired
    case httpStatus(Int)
    case emptySubscription
    case unsupportedConfiguration(String)
    case responseTooLarge

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Некорректная ссылка подписки."
        case .httpsRequired: return "Подписка должна использовать защищённый адрес HTTPS."
        case .httpStatus(let code): return "Сервер подписки вернул HTTP \(code)."
        case .emptySubscription: return "В подписке не найдено поддерживаемых серверов."
        case .unsupportedConfiguration(let value): return "Не удалось разобрать конфигурацию: \(value)"
        case .responseTooLarge: return "Ответ подписки слишком большой."
        }
    }
}

enum SubscriptionParser {
    static func parse(_ text: String, source: String) throws -> [ServerProfile] {
        let decoded = decodeSubscriptionBody(text) ?? text
        var profiles: [ServerProfile] = []

        for rawLine in decoded.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            if let profile = parseServer(line, source: source) {
                profiles.append(profile)
            }
        }

        var seen = Set<String>()
        profiles = profiles.filter { seen.insert($0.id).inserted }
        guard !profiles.isEmpty else { throw SubscriptionError.emptySubscription }
        return profiles
    }

    private static func decodeSubscriptionBody(_ input: String) -> String? {
        let compact = input.filter { !$0.isWhitespace }
        guard !compact.isEmpty else { return nil }
        let normalized = compact
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padded = normalized + String(repeating: "=", count: (4 - normalized.count % 4) % 4)
        guard let data = Data(base64Encoded: padded),
              let value = String(data: data, encoding: .utf8),
              value.contains("://") else { return nil }
        return value
    }

    private static func parseServer(_ raw: String, source: String) -> ServerProfile? {
        if raw.lowercased().hasPrefix("vmess://") {
            return parseVMess(raw, source: source)
        }
        guard let components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased() else { return nil }

        let proto: VPNProtocol
        switch scheme {
        case "vless": proto = .vless
        case "trojan": proto = .trojan
        case "ss": proto = .shadowsocks
        case "hysteria2", "hy2": proto = .hysteria2
        case "socks", "socks5": proto = .socks5
        case "wireguard": proto = .wireguard
        default: return nil
        }

        guard let host = components.host, !host.isEmpty else { return nil }
        let port = components.port ?? defaultPort(for: proto)
        guard (1...65535).contains(port) else { return nil }
        let name = components.fragment?
            .removingPercentEncoding?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nonEmpty ?? host

        return ServerProfile(
            id: stableID(raw),
            name: name,
            host: host,
            port: port,
            protocolType: proto,
            source: source,
            rawConfiguration: raw
        )
    }

    private static func parseVMess(_ raw: String, source: String) -> ServerProfile? {
        let payload = String(raw.dropFirst("vmess://".count))
        guard let data = decodeBase64(payload),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let host = object["add"] as? String, !host.isEmpty else { return nil }
        let port = (object["port"] as? String).flatMap(Int.init)
            ?? (object["port"] as? Int) ?? 443
        guard (1...65535).contains(port) else { return nil }
        let name = (object["ps"] as? String)?.nonEmpty ?? host
        return ServerProfile(
            id: stableID(raw), name: name, host: host, port: port,
            protocolType: .vmess, source: source, rawConfiguration: raw
        )
    }

    private static func decodeBase64(_ value: String) -> Data? {
        let normalized = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padded = normalized + String(repeating: "=", count: (4 - normalized.count % 4) % 4)
        return Data(base64Encoded: padded)
    }

    private static func defaultPort(for proto: VPNProtocol) -> Int {
        switch proto {
        case .shadowsocks, .socks5: return 1080
        default: return 443
        }
    }

    private static func stableID(_ value: String) -> String {
        // Stable, non-cryptographic identity used only for local list de-duplication.
        String(value.utf8.reduce(UInt64(14695981039346656037)) {
            ($0 ^ UInt64($1)) &* 1099511628211
        }, radix: 16)
    }
}

@MainActor
final class SubscriptionStore: ObservableObject {
    @Published private(set) var profiles: [ServerProfile] = []
    @Published private(set) var subscriptionURL: String?
    @Published private(set) var isLoading = false
    @Published var lastError: String?

    private let defaultsKey = "vpnhow.subscription.url"
    private let profilesKey = "vpnhow.subscription.profiles"

    init() {
        subscriptionURL = UserDefaults.standard.string(forKey: defaultsKey)
        if let data = UserDefaults.standard.data(forKey: profilesKey),
           let saved = try? JSONDecoder().decode([ServerProfile].self, from: data) {
            profiles = saved
        }
    }

    func importSubscription(_ value: String) async {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            lastError = SubscriptionError.invalidURL.localizedDescription
            return
        }

        isLoading = true
        lastError = nil
        defer { isLoading = false }

        do {
            let parsed: [ServerProfile]
            if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
                guard let url = URL(string: trimmed), url.host != nil else {
                    throw SubscriptionError.invalidURL
                }
                guard url.scheme?.lowercased() == "https" else {
                    throw SubscriptionError.httpsRequired
                }
                var request = URLRequest(url: url)
                request.timeoutInterval = 25
                request.setValue("VPN-how/0.2", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse,
                      (200...299).contains(http.statusCode) else {
                    let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                    throw SubscriptionError.httpStatus(code)
                }
                guard data.count <= 2_000_000 else { throw SubscriptionError.responseTooLarge }
                guard let body = String(data: data, encoding: .utf8) else {
                    throw SubscriptionError.emptySubscription
                }
                parsed = try SubscriptionParser.parse(body, source: trimmed)
                subscriptionURL = trimmed
                UserDefaults.standard.set(trimmed, forKey: defaultsKey)
            } else {
                parsed = try SubscriptionParser.parse(trimmed, source: "manual")
            }

            profiles = parsed
            if let encoded = try? JSONEncoder().encode(parsed) {
                UserDefaults.standard.set(encoded, forKey: profilesKey)
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func refreshSubscription() async {
        guard let subscriptionURL else {
            lastError = "Сначала добавь ссылку на подписку."
            return
        }
        await importSubscription(subscriptionURL)
    }

    func removeSubscription() {
        profiles = []
        subscriptionURL = nil
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        UserDefaults.standard.removeObject(forKey: profilesKey)
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
