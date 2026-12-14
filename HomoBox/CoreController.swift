//
//  CoreController.swift
//  HomoBox
//

import Foundation

enum CoreControllerError: LocalizedError {
    case badStatus(Int, String)

    var errorDescription: String? {
        switch self {
        case .badStatus(let code, let message):
            message.isEmpty ? String(localized: "Core API request failed (HTTP \(code))") : message
        }
    }
}

/// 内核的 RESTful API（external-controller）
nonisolated struct CoreController {
    static let host = "127.0.0.1"
    static let port = 9097

    var secret: String
    /// 面板目录（external-ui），相对内核工作目录
    var uiPath: String

    var address: String { "\(Self.host):\(Self.port)" }

    private var baseURL: URL { URL(string: "http://\(address)")! }

    /// 首次使用时生成随机密钥和面板目录并保存，使面板中保存的后端在重启后依然有效
    static func load() -> CoreController {
        CoreController(
            secret: stored("controllerSecret") { UUID().uuidString },
            uiPath: stored("externalUIPath") { randomPath() }
        )
    }

    private static func stored(_ key: String, default make: () -> String) -> String {
        if let value = UserDefaults.standard.string(forKey: key), !value.isEmpty {
            return value
        }
        let value = make()
        UserDefaults.standard.set(value, forKey: key)
        return value
    }

    /// 数字和小写字母组成的随机目录名
    private static func randomPath() -> String {
        let characters = "0123456789abcdefghijklmnopqrstuvwxyz"
        return String((0..<16).map { _ in characters.randomElement()! })
    }

    /// 打开内核托管的面板，通过 zashboard 的 hash 路由自动传入连接参数
    func panelURL(uiName: String?) -> URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        components.path = uiName.map { "/ui/\($0)/" } ?? "/ui/"
        var route = URLComponents()
        route.queryItems = [
            URLQueryItem(name: "hostname", value: Self.host),
            URLQueryItem(name: "port", value: String(Self.port)),
            URLQueryItem(name: "secret", value: secret),
        ]
        // 路由查询参数中的加号须编码，避免被前端解析为空格。
        let query = route.percentEncodedQuery!.replacingOccurrences(of: "+", with: "%2B")
        components.percentEncodedFragment = "/setup?\(query)"
        return components.url!
    }

    /// POST /upgrade/ui，从 external-ui-url 重新下载面板
    func upgradeUI() async throws {
        try await send("POST", "/upgrade/ui", timeout: 120)
    }

    /// 优先通过运行中的本地代理请求数据，失败时回退直连
    static func fetchData(for request: URLRequest, proxyPorts: ProxyPorts?) async throws -> Data {
        if let proxyDictionary = Self.proxyDictionary(for: proxyPorts) {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.connectionProxyDictionary = proxyDictionary
            let session = URLSession(configuration: configuration)
            defer { session.finishTasksAndInvalidate() }
            if let data = try? await Self.downloadData(for: request, using: session) {
                return data
            }
        }
        return try await Self.downloadData(for: request, using: .shared)
    }

    private static func downloadData(for request: URLRequest, using session: URLSession) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw CoreControllerError.badStatus(http.statusCode, "")
        }
        return data
    }

    private static func proxyDictionary(for ports: ProxyPorts?) -> [AnyHashable: Any]? {
        guard let ports else { return nil }
        var dict: [AnyHashable: Any] = [:]
        if let http = ports.http {
            dict[kCFNetworkProxiesHTTPEnable] = true
            dict[kCFNetworkProxiesHTTPProxy] = Self.host
            dict[kCFNetworkProxiesHTTPPort] = http
            dict["HTTPSEnable"] = true
            dict["HTTPSProxy"] = Self.host
            dict["HTTPSPort"] = http
        } else if let socks = ports.socks {
            dict[kCFNetworkProxiesSOCKSEnable] = true
            dict[kCFNetworkProxiesSOCKSProxy] = Self.host
            dict[kCFNetworkProxiesSOCKSPort] = socks
        }
        return dict.isEmpty ? nil : dict
    }

    /// GET /version，返回内核版本
    func version() async throws -> String {
        struct Response: Decodable { var version: String }
        let data = try await send("GET", "/version", timeout: 1)
        return try JSONDecoder().decode(Response.self, from: data).version
    }

    /// 内核当前生效的设置，仅解析需要同步的字段
    struct RuntimeConfig: Decodable {
        struct Tun: Decodable { var enable: Bool }
        var mode: String
        var tun: Tun?
        var mixedPort: Int?
        var port: Int?
        var socksPort: Int?

        private enum CodingKeys: String, CodingKey {
            case mode, tun, port
            case mixedPort = "mixed-port"
            case socksPort = "socks-port"
        }
    }

    /// GET /configs，读取内核当前设置（可能已被面板修改）
    func configs() async throws -> RuntimeConfig {
        let data = try await send("GET", "/configs")
        return try JSONDecoder().decode(RuntimeConfig.self, from: data)
    }

    /// PATCH /configs，仅修改运行中的部分字段
    func patchConfigs(_ body: [String: Any]) async throws {
        try await send("PATCH", "/configs", body: body)
    }

    /// 节点或策略组，策略组才有 all 和 now
    struct Proxy: Decodable {
        struct History: Decodable { var delay: Int }
        struct Extra: Decodable { var history: [History]? }
        var type: String
        var all: [String]?
        var now: String?
        var hidden: Bool?
        var history: [History]?
        /// 按测速 URL 分别记录的结果，策略组自定义了 url 时测速结果只在这里
        var extra: [String: Extra]?
        /// 策略组的测速 URL
        var testUrl: String?
    }

    /// GET /proxies，读取全部节点和策略组
    func proxies() async throws -> [String: Proxy] {
        struct Response: Decodable { var proxies: [String: Proxy] }
        let data = try await send("GET", "/proxies")
        return try JSONDecoder().decode(Response.self, from: data).proxies
    }

    /// PUT /proxies/{group}，切换策略组选中的节点
    func selectProxy(_ name: String, in group: String) async throws {
        try await send("PUT", Self.proxyPath(group), body: ["name": name])
    }

    /// GET /proxies/{name}/delay，测试单个节点或策略组当前出口延迟（毫秒）
    func proxyDelay(_ name: String, url: String, timeout: Int = 5000) async throws -> Int {
        struct Response: Decodable { var delay: Int }
        let path = Self.delayQueryPath(basePath: Self.proxyPath(name) + "/delay", url: url, timeout: timeout)
        let data = try await send("GET", path, timeout: TimeInterval(timeout) / 1000 + 2)
        return try JSONDecoder().decode(Response.self, from: data).delay
    }

    /// GET /providers/proxies/{provider}/{name}/healthcheck，测试代理提供者内的单个节点延迟（毫秒）
    func providerProxyDelay(_ name: String, in providerName: String, url: String, timeout: Int = 5000) async throws -> Int {
        struct Response: Decodable { var delay: Int }
        let basePath = Self.encodedPath(prefix: "/providers/proxies/", segment: providerName)
            + Self.encodedPath(prefix: "/", segment: name)
            + "/healthcheck"
        let path = Self.delayQueryPath(basePath: basePath, url: url, timeout: timeout)
        let data = try await send("GET", path, timeout: TimeInterval(timeout) / 1000 + 2)
        return try JSONDecoder().decode(Response.self, from: data).delay
    }

    /// GET /group/{group}/delay，并发测试策略组下全部成员（含 proxy-providers 节点），返回节点名到毫秒延迟的映射
    func groupDelay(_ groupName: String, url: String, timeout: Int = 5000) async throws -> [String: Int] {
        let basePath = Self.encodedPath(prefix: "/group/", segment: groupName) + "/delay"
        let path = Self.delayQueryPath(basePath: basePath, url: url, timeout: timeout)
        let data = try await send("GET", path, timeout: TimeInterval(timeout) / 1000 + 3)
        return try JSONDecoder().decode([String: Int].self, from: data)
    }

    /// GET /providers/proxies，提取外部代理提供者里的全部节点及其所属提供者名称（mihomo 不将这些节点暴露在 /proxies 顶层）
    func proxyProviderProxies() async throws -> (proxies: [String: Proxy], providerByProxy: [String: String]) {
        struct RawProviderProxy: Decodable {
            var name: String?
            var type: String
            var all: [String]?
            var now: String?
            var hidden: Bool?
            var history: [Proxy.History]?
            var extra: [String: Proxy.Extra]?
            var testUrl: String?
        }
        struct RawProvider: Decodable {
            var vehicleType: String?
            var proxies: [RawProviderProxy]?
        }
        struct Response: Decodable {
            var providers: [String: RawProvider]?
        }

        let data = try await send("GET", "/providers/proxies")
        let providers = try JSONDecoder().decode(Response.self, from: data).providers ?? [:]

        var merged: [String: Proxy] = [:]
        var providerByProxy: [String: String] = [:]
        for (providerKey, provider) in providers {
            guard provider.vehicleType != "Compatible" else { continue }
            for raw in provider.proxies ?? [] {
                guard let name = raw.name, !name.isEmpty else { continue }
                merged[name] = Proxy(
                    type: raw.type,
                    all: raw.all,
                    now: raw.now,
                    hidden: raw.hidden,
                    history: raw.history,
                    extra: raw.extra,
                    testUrl: raw.testUrl
                )
                providerByProxy[name] = providerKey
            }
        }
        return (merged, providerByProxy)
    }

    private static func delayQueryPath(basePath: String, url: String, timeout: Int) -> String {
        var components = URLComponents()
        components.percentEncodedPath = basePath
        components.queryItems = [
            URLQueryItem(name: "timeout", value: String(timeout)),
            URLQueryItem(name: "url", value: url),
        ]
        return components.string ?? basePath
    }

    private static func proxyPath(_ group: String) -> String {
        encodedPath(prefix: "/proxies/", segment: group)
    }

    private static func encodedPath(prefix: String, segment: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove("/")
        return prefix + (segment.addingPercentEncoding(withAllowedCharacters: allowed) ?? segment)
    }

    /// 构造 WebSocket 连接请求，附带 Bearer 鉴权头
    private func webSocketRequest(path: String, queryItems: [URLQueryItem] = []) -> URLRequest {
        var components = URLComponents()
        components.scheme = "ws"
        components.host = Self.host
        components.port = Self.port
        components.path = path
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        return request
    }

    /// ws://127.0.0.1:9097/traffic 实时流量订阅请求
    func trafficWebSocketRequest() -> URLRequest {
        webSocketRequest(path: "/traffic")
    }

    /// ws://127.0.0.1:9097/logs?level=... 实时日志订阅请求
    func logsWebSocketRequest(level: String) -> URLRequest {
        webSocketRequest(path: "/logs", queryItems: [URLQueryItem(name: "level", value: level)])
    }

    /// GET /connections，读取累计下载、上传流量与活跃连接数
    func connectionsSummary() async throws -> ConnectionsSummary {
        struct EmptyConnection: Decodable {}
        struct Response: Decodable {
            var downloadTotal: Int64?
            var uploadTotal: Int64?
            var connections: [EmptyConnection]?
        }
        let data = try await send("GET", "/connections")
        let response = try JSONDecoder().decode(Response.self, from: data)
        return ConnectionsSummary(
            downloadTotal: response.downloadTotal ?? 0,
            uploadTotal: response.uploadTotal ?? 0,
            activeCount: response.connections?.count ?? 0
        )
    }

    /// GET /providers/proxies，读取外部代理提供者（过滤 Compatible 内置占位项）
    func proxyProviders() async throws -> [ProxyProviderInfo] {
        struct RawSubscriptionInfo: Decodable {
            var upload: Int64?
            var download: Int64?
            var total: Int64?
            var expire: Int64?

            private enum CodingKeys: String, CodingKey {
                case Upload, Download, Total, Expire
                case upload, download, total, expire
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                upload = try container.decodeIfPresent(Int64.self, forKey: .Upload)
                    ?? container.decodeIfPresent(Int64.self, forKey: .upload)
                download = try container.decodeIfPresent(Int64.self, forKey: .Download)
                    ?? container.decodeIfPresent(Int64.self, forKey: .download)
                total = try container.decodeIfPresent(Int64.self, forKey: .Total)
                    ?? container.decodeIfPresent(Int64.self, forKey: .total)
                expire = try container.decodeIfPresent(Int64.self, forKey: .Expire)
                    ?? container.decodeIfPresent(Int64.self, forKey: .expire)
            }
        }
        struct RawProxy: Decodable {}
        struct RawProvider: Decodable {
            var name: String?
            var vehicleType: String?
            var proxies: [RawProxy]?
            var updatedAt: String?
            var subscriptionInfo: RawSubscriptionInfo?
        }
        struct Response: Decodable {
            var providers: [String: RawProvider]?
        }

        let data = try await send("GET", "/providers/proxies")
        let providers = try JSONDecoder().decode(Response.self, from: data).providers ?? [:]
        return providers.compactMap { key, raw in
            let vehicleType = raw.vehicleType ?? ""
            guard vehicleType != "Compatible" else { return nil }
            let name = (raw.name?.isEmpty == false ? raw.name : nil) ?? key
            let subInfo = raw.subscriptionInfo.map {
                ProxyProviderInfo.SubscriptionInfo(
                    upload: $0.upload,
                    download: $0.download,
                    total: $0.total,
                    expire: $0.expire
                )
            }
            return ProxyProviderInfo(
                name: name,
                vehicleType: vehicleType,
                proxyCount: raw.proxies?.count ?? 0,
                updatedAt: Self.parseISO8601Date(raw.updatedAt),
                subscriptionInfo: subInfo
            )
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// PUT /providers/proxies/{name}，更新指定代理提供者
    func updateProxyProvider(_ name: String) async throws {
        try await send("PUT", Self.encodedPath(prefix: "/providers/proxies/", segment: name), timeout: 30)
    }

    /// GET /providers/rules，读取外部规则集提供者
    func ruleProviders() async throws -> [RuleProviderInfo] {
        struct RawProvider: Decodable {
            var name: String?
            var behavior: String?
            var vehicleType: String?
            var ruleCount: Int?
            var updatedAt: String?
        }
        struct Response: Decodable {
            var providers: [String: RawProvider]?
        }

        let data = try await send("GET", "/providers/rules")
        let providers = try JSONDecoder().decode(Response.self, from: data).providers ?? [:]
        return providers.map { key, raw in
            let name = (raw.name?.isEmpty == false ? raw.name : nil) ?? key
            return RuleProviderInfo(
                name: name,
                behavior: raw.behavior ?? "",
                vehicleType: raw.vehicleType ?? "",
                ruleCount: raw.ruleCount ?? 0,
                updatedAt: Self.parseISO8601Date(raw.updatedAt)
            )
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// PUT /providers/rules/{name}，更新指定规则集提供者
    func updateRuleProvider(_ name: String) async throws {
        try await send("PUT", Self.encodedPath(prefix: "/providers/rules/", segment: name), timeout: 30)
    }

    /// 经运行中的本地代理按需探测公网出口 IP（优先 api.ip.sb，失败回退 ipapi.co）
    static func detectPublicIP(proxyPorts: ProxyPorts?) async throws -> PublicIPInfo {
        struct RawGeoIP: Decodable {
            var ip: String?
            var country: String?
            var countryName: String?
            var region: String?
            var city: String?

            private enum CodingKeys: String, CodingKey {
                case ip, country, region, city
                case countryName = "country_name"
            }
        }

        func requestGeoIP(urlString: String) async throws -> PublicIPInfo {
            var request = URLRequest(url: URL(string: urlString)!, timeoutInterval: 8)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("HomoBox/1.0", forHTTPHeaderField: "User-Agent")
            let data = try await fetchData(for: request, proxyPorts: proxyPorts)
            let decoded = try JSONDecoder().decode(RawGeoIP.self, from: data)
            guard let ip = decoded.ip?.trimmingCharacters(in: .whitespacesAndNewlines), !ip.isEmpty else {
                throw URLError(.cannotParseResponse)
            }
            let country = (decoded.countryName?.isEmpty == false ? decoded.countryName : nil)
                ?? (decoded.country?.isEmpty == false ? decoded.country : nil)
            let city = (decoded.city?.isEmpty == false ? decoded.city : nil)
                ?? (decoded.region?.isEmpty == false ? decoded.region : nil)
            var parts: [String] = []
            if let country { parts.append(country) }
            if let city, city != country { parts.append(city) }
            let location = parts.isEmpty ? nil : parts.joined(separator: " · ")
            return PublicIPInfo(ip: ip, location: location)
        }

        do {
            return try await requestGeoIP(urlString: "https://api.ip.sb/geoip")
        } catch {
            return try await requestGeoIP(urlString: "https://ipapi.co/json/")
        }
    }

    /// 解析 mihomo 返回的 RFC3339 时间戳，兼容带/不带小数秒及零值时间
    private static func parseISO8601Date(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty, !raw.hasPrefix("0001-") else { return nil }
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractionalFormatter.date(from: raw) {
            return date
        }
        let standardFormatter = ISO8601DateFormatter()
        standardFormatter.formatOptions = [.withInternetDateTime]
        return standardFormatter.date(from: raw)
    }

    /// DELETE /connections，关闭当前所有连接
    func closeAllConnections() async throws {
        try await send("DELETE", "/connections")
    }

    /// POST /cache/dns/flush，清空内核 DNS 缓存
    func flushDNSCache() async throws {
        try await send("POST", "/cache/dns/flush")
    }

    /// PUT /configs，以完整配置内容重新加载内核
    func reloadConfigs(payload: String) async throws {
        try await send("PUT", "/configs?force=true", body: ["path": "", "payload": payload], timeout: 30)
    }

    @discardableResult
    private func send(_ method: String, _ path: String, body: [String: Any]? = nil, timeout: TimeInterval = 5) async throws -> Data {
        var request = URLRequest(url: URL(string: path, relativeTo: baseURL)!, timeoutInterval: timeout)
        request.httpMethod = method
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            struct Message: Decodable { var message: String }
            let message = (try? JSONDecoder().decode(Message.self, from: data))?.message ?? ""
            throw CoreControllerError.badStatus(http.statusCode, message)
        }
        return data
    }
}

/// 代理提供者信息（GET /providers/proxies）
nonisolated struct ProxyProviderInfo: Identifiable, Equatable {
    struct SubscriptionInfo: Equatable {
        var upload: Int64?
        var download: Int64?
        var total: Int64?
        var expire: Int64?
    }

    var name: String
    var vehicleType: String
    var proxyCount: Int
    var updatedAt: Date?
    var subscriptionInfo: SubscriptionInfo?
    var id: String { name }
}

/// 规则集提供者信息（GET /providers/rules）
nonisolated struct RuleProviderInfo: Identifiable, Equatable {
    var name: String
    var behavior: String
    var vehicleType: String
    var ruleCount: Int
    var updatedAt: Date?
    var id: String { name }
}

/// 连接流量累计摘要（GET /connections）
nonisolated struct ConnectionsSummary: Equatable {
    var downloadTotal: Int64
    var uploadTotal: Int64
    var activeCount: Int
}

/// 公网出口 IP 探测结果
nonisolated struct PublicIPInfo: Equatable {
    var ip: String
    var location: String?

    var displayText: String {
        if let location, !location.isEmpty { return "\(ip) (\(location))" }
        return ip
    }
}
