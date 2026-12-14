//
//  CoreMonitor.swift
//  HomoBox
//
//  监听运行中的内核实时流量、累计统计、提供者列表、出口 IP 与日志流
//

import Foundation
import Observation

/// 实时日志级别过滤选项
nonisolated enum LogLevelFilter: String, CaseIterable, Identifiable, Equatable {
    case debug
    case info
    case warning
    case error
    case silent

    var id: Self { self }
    var apiValue: String { rawValue }

    var badgeTitle: String {
        switch self {
        case .debug: "DEBUG"
        case .info: "INFO"
        case .warning: "WARN"
        case .error: "ERROR"
        case .silent: "SILENT"
        }
    }

    var severityRank: Int {
        switch self {
        case .debug: 0
        case .info: 1
        case .warning: 2
        case .error: 3
        case .silent: 4
        }
    }
}

/// 单条实时日志记录
nonisolated struct LogEntry: Identifiable, Equatable {
    let id: UUID
    let timestamp: Date
    let level: LogLevelFilter
    let payload: String
}

/// 单秒实时流量采样点
nonisolated struct TrafficSample: Identifiable, Equatable {
    let id: UUID
    let timestamp: Date
    let down: Int64
    let up: Int64
}

/// 负责向运行中的 mihomo 内核订阅 WebSocket 流并管理统计与提供者刷新
@Observable
final class CoreMonitor {
    private(set) var downRate: Int64 = 0
    private(set) var upRate: Int64 = 0
    private(set) var trafficHistory: [TrafficSample] = []

    private(set) var downloadTotal: Int64 = 0
    private(set) var uploadTotal: Int64 = 0
    private(set) var activeConnectionCount: Int?

    private(set) var publicIP: PublicIPInfo?
    private(set) var isDetectingIP: Bool = false
    private(set) var ipError: String?

    private(set) var proxyProviders: [ProxyProviderInfo] = []
    private(set) var ruleProviders: [RuleProviderInfo] = []
    private(set) var updatingProxyProviders: Set<String> = []
    private(set) var updatingRuleProviders: Set<String> = []
    private(set) var isLoadingProviders: Bool = false

    private(set) var logEntries: [LogEntry] = []
    var logStreamLevel: LogLevelFilter {
        didSet {
            guard logStreamLevel != oldValue else { return }
            UserDefaults.standard.set(logStreamLevel.rawValue, forKey: Self.logLevelKey)
            if shouldConnectLogs {
                restartLogsStream()
            } else {
                stopLogsStream()
            }
        }
    }
    private(set) var isLogStreamConnected: Bool = false

    @ObservationIgnored private let core: CoreManager
    @ObservationIgnored private var isPanelOpen = false
    @ObservationIgnored private var isLogsTabActive = false
    @ObservationIgnored private var trafficTask: Task<Void, Never>?
    @ObservationIgnored private var activeTrafficStreamID: UUID?
    @ObservationIgnored private var statsPollingTask: Task<Void, Never>?
    @ObservationIgnored private var logsTask: Task<Void, Never>?
    @ObservationIgnored private var activeLogsStreamID: UUID?

    @ObservationIgnored private static let maxTrafficSamples = 60
    @ObservationIgnored private static let maxLogEntries = 500
    @ObservationIgnored private static let statsRefreshInterval = Duration.seconds(3)
    @ObservationIgnored private static let logLevelKey = "logStreamLevel"

    init(core: CoreManager) {
        self.core = core
        self.logStreamLevel = UserDefaults.standard
            .string(forKey: Self.logLevelKey)
            .flatMap(LogLevelFilter.init) ?? .info
        observeCoreStatus()
    }

    // MARK: - 生命周期与流控

    /// 面板打开或关闭时启停累计统计定时刷新与提供者加载
    func setPanelOpen(_ open: Bool) {
        guard isPanelOpen != open else { return }
        isPanelOpen = open
        if open {
            if core.status == .running {
                startStatsPolling()
                Task { await refreshStatsAndProvidersAsync() }
            }
            updateLogsConnection()
        } else {
            stopStatsPolling()
            stopLogsStream()
        }
    }

    /// 仅当面板打开、日志页激活且内核运行时建立 /logs WebSocket 连接
    func setLogsTabActive(_ active: Bool) {
        guard isLogsTabActive != active else { return }
        isLogsTabActive = active
        updateLogsConnection()
    }

    /// 立即刷新累计流量及代理/规则提供者列表
    func refreshStatsAndProviders() {
        Task { await refreshStatsAndProvidersAsync() }
    }

    // MARK: - 公网出口 IP

    /// 按需通过运行中的本地代理探测公网出口 IP
    func detectPublicIP() {
        guard core.status == .running, !isDetectingIP else { return }
        isDetectingIP = true
        ipError = nil
        let ports = core.currentProxyPorts

        Task {
            defer { isDetectingIP = false }
            do {
                let info = try await CoreController.detectPublicIP(proxyPorts: ports)
                guard core.status == .running else { return }
                publicIP = info
                ipError = nil
            } catch {
                guard core.status == .running else { return }
                ipError = error.localizedDescription
            }
        }
    }

    // MARK: - 提供者更新

    /// 更新指定代理提供者并刷新列表与内核策略组
    func updateProxyProvider(_ name: String) {
        guard core.status == .running, !updatingProxyProviders.contains(name) else { return }
        updatingProxyProviders.insert(name)
        let controller = core.controller

        Task {
            defer { updatingProxyProviders.remove(name) }
            do {
                try await controller.updateProxyProvider(name)
                await reloadProxyProviders()
                core.refreshNow()
            } catch {
                NSLog("更新代理提供者 \(name) 失败：\(error)")
                Notifier.post(id: "proxyProvider", title: "Failed to Update Proxy Provider", body: error.localizedDescription)
            }
        }
    }

    /// 并发更新全部代理提供者并刷新列表与内核策略组
    func updateAllProxyProviders() {
        let controller = core.controller
        updateAllProviders(
            allNames: proxyProviders.map(\.name),
            inFlight: \.updatingProxyProviders,
            logLabel: "代理提供者",
            notificationID: "proxyProvider",
            failureTitle: "Failed to Update Proxy Provider",
            updateOne: { name in try await controller.updateProxyProvider(name) },
            onFinished: { [weak self] in
                await self?.reloadProxyProviders()
                self?.core.refreshNow()
            }
        )
    }

    /// 更新指定规则集提供者并刷新列表
    func updateRuleProvider(_ name: String) {
        guard core.status == .running, !updatingRuleProviders.contains(name) else { return }
        updatingRuleProviders.insert(name)
        let controller = core.controller

        Task {
            defer { updatingRuleProviders.remove(name) }
            do {
                try await controller.updateRuleProvider(name)
                await reloadRuleProviders()
            } catch {
                NSLog("更新规则集 \(name) 失败：\(error)")
                Notifier.post(id: "ruleProvider", title: "Failed to Update Rule Provider", body: error.localizedDescription)
            }
        }
    }

    /// 并发更新全部规则集提供者并刷新列表
    func updateAllRuleProviders() {
        let controller = core.controller
        updateAllProviders(
            allNames: ruleProviders.map(\.name),
            inFlight: \.updatingRuleProviders,
            logLabel: "规则集",
            notificationID: "ruleProvider",
            failureTitle: "Failed to Update Rule Provider",
            updateOne: { name in try await controller.updateRuleProvider(name) },
            onFinished: { [weak self] in
                await self?.reloadRuleProviders()
            }
        )
    }

    /// 并发批量更新提供者的共享流程
    private func updateAllProviders(
        allNames: [String],
        inFlight: ReferenceWritableKeyPath<CoreMonitor, Set<String>>,
        logLabel: String,
        notificationID: String,
        failureTitle: LocalizedStringResource,
        updateOne: @escaping @Sendable (String) async throws -> Void,
        onFinished: @escaping () async -> Void
    ) {
        guard core.status == .running else { return }
        let names = allNames.filter { !self[keyPath: inFlight].contains($0) }
        guard !names.isEmpty else { return }

        for name in names {
            self[keyPath: inFlight].insert(name)
        }

        Task {
            defer {
                for name in names {
                    self[keyPath: inFlight].remove(name)
                }
            }

            let firstError: Error? = await withTaskGroup(of: (String, Error?).self) { group in
                for name in names {
                    group.addTask {
                        do {
                            try await updateOne(name)
                            return (name, nil)
                        } catch {
                            return (name, error)
                        }
                    }
                }
                var capturedError: Error?
                for await (name, error) in group {
                    self[keyPath: inFlight].remove(name)
                    if let error {
                        NSLog("更新\(logLabel) \(name) 失败：\(error)")
                        if capturedError == nil { capturedError = error }
                    }
                }
                return capturedError
            }

            await onFinished()
            if let firstError {
                Notifier.post(id: notificationID, title: failureTitle, body: firstError.localizedDescription)
            }
        }
    }

    // MARK: - 日志操作

    /// 清空已缓存的实时日志条目
    func clearLogs() {
        logEntries.removeAll()
    }

    /// 导出当前实时日志为纯文本
    func exportLogsText() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return logEntries.map { entry in
            "[\(formatter.string(from: entry.timestamp))] [\(entry.level.badgeTitle)] \(entry.payload)"
        }.joined(separator: "\n")
    }

    // MARK: - 内部状态监听与数据拉取

    private var shouldConnectLogs: Bool {
        isPanelOpen && isLogsTabActive && core.status == .running && logStreamLevel != .silent
    }

    private func observeCoreStatus() {
        let status = withObservationTracking {
            core.status
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeCoreStatus()
            }
        }
        handleCoreStatusChange(status)
    }

    private func handleCoreStatusChange(_ status: CoreManager.Status) {
        if status == .running {
            startTrafficStream()
            if isPanelOpen {
                startStatsPolling()
                Task { await refreshStatsAndProvidersAsync() }
            }
            updateLogsConnection()
        } else {
            stopTrafficStream()
            stopStatsPolling()
            stopLogsStream()
            resetRuntimeMetrics()
        }
    }

    private func resetRuntimeMetrics() {
        downRate = 0
        upRate = 0
        trafficHistory.removeAll()
        downloadTotal = 0
        uploadTotal = 0
        activeConnectionCount = nil
        publicIP = nil
        isDetectingIP = false
        ipError = nil
        proxyProviders.removeAll()
        ruleProviders.removeAll()
        updatingProxyProviders.removeAll()
        updatingRuleProviders.removeAll()
        isLoadingProviders = false
    }

    private func refreshStatsAndProvidersAsync() async {
        guard core.status == .running else { return }
        isLoadingProviders = true
        defer { isLoadingProviders = false }
        async let summaryTask: Void = reloadConnectionsSummary()
        async let proxyTask: Void = reloadProxyProviders()
        async let ruleTask: Void = reloadRuleProviders()
        _ = await (summaryTask, proxyTask, ruleTask)
    }

    private func reloadConnectionsSummary() async {
        guard core.status == .running else { return }
        if let summary = try? await core.controller.connectionsSummary(), core.status == .running {
            downloadTotal = summary.downloadTotal
            uploadTotal = summary.uploadTotal
            activeConnectionCount = summary.activeCount
        } else {
            activeConnectionCount = nil
        }
    }

    private func reloadProxyProviders() async {
        guard core.status == .running else { return }
        if let list = try? await core.controller.proxyProviders(), core.status == .running {
            proxyProviders = list
        }
    }

    private func reloadRuleProviders() async {
        guard core.status == .running else { return }
        if let list = try? await core.controller.ruleProviders(), core.status == .running {
            ruleProviders = list
        }
    }

    private func startStatsPolling() {
        guard statsPollingTask == nil else { return }
        statsPollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.statsRefreshInterval)
                guard let self, !Task.isCancelled, self.core.status == .running, self.isPanelOpen else { return }
                await self.reloadConnectionsSummary()
            }
        }
    }

    private func stopStatsPolling() {
        statsPollingTask?.cancel()
        statsPollingTask = nil
    }

    // MARK: - /traffic WebSocket

    private func startTrafficStream() {
        guard trafficTask == nil else { return }
        let streamID = UUID()
        activeTrafficStreamID = streamID
        trafficTask = Task { [weak self] in
            struct RawTraffic: Decodable {
                var up: Int64
                var down: Int64
            }

            var backoffSeconds: Double = 1
            while let self,
                  !Task.isCancelled,
                  self.activeTrafficStreamID == streamID,
                  self.core.status == .running {
                let request = self.core.controller.trafficWebSocketRequest()
                let socket = URLSession.shared.webSocketTask(with: request)
                socket.resume()

                do {
                    while !Task.isCancelled,
                          self.activeTrafficStreamID == streamID,
                          self.core.status == .running {
                        let message = try await socket.receive()
                        guard self.activeTrafficStreamID == streamID else { break }
                        guard let data = Self.messageData(from: message),
                              let sample = try? JSONDecoder().decode(RawTraffic.self, from: data)
                        else { continue }

                        backoffSeconds = 1
                        self.downRate = sample.down
                        self.upRate = sample.up
                        self.trafficHistory.append(
                            TrafficSample(id: UUID(), timestamp: Date(), down: sample.down, up: sample.up)
                        )
                        if self.trafficHistory.count > Self.maxTrafficSamples {
                            self.trafficHistory.removeFirst(self.trafficHistory.count - Self.maxTrafficSamples)
                        }
                    }
                    socket.cancel(with: .goingAway, reason: nil)
                } catch {
                    socket.cancel(with: .goingAway, reason: nil)
                    guard !Task.isCancelled,
                          self.activeTrafficStreamID == streamID,
                          self.core.status == .running
                    else { break }
                    self.downRate = 0
                    self.upRate = 0
                    try? await Task.sleep(for: .seconds(backoffSeconds))
                    backoffSeconds = min(backoffSeconds * 2, 15)
                }
            }
        }
    }

    private func stopTrafficStream() {
        activeTrafficStreamID = nil
        trafficTask?.cancel()
        trafficTask = nil
    }

    // MARK: - /logs WebSocket

    private func updateLogsConnection() {
        if shouldConnectLogs {
            startLogsStream()
        } else {
            stopLogsStream()
        }
    }

    private func restartLogsStream() {
        stopLogsStream()
        updateLogsConnection()
    }

    private func startLogsStream() {
        guard logsTask == nil, shouldConnectLogs else { return }
        let level = logStreamLevel.apiValue
        let streamID = UUID()
        activeLogsStreamID = streamID
        logsTask = Task { [weak self] in
            struct RawLog: Decodable {
                var type: String
                var payload: String
            }

            var backoffSeconds: Double = 1
            while let self,
                  !Task.isCancelled,
                  self.activeLogsStreamID == streamID,
                  self.shouldConnectLogs {
                let request = self.core.controller.logsWebSocketRequest(level: level)
                let socket = URLSession.shared.webSocketTask(with: request)
                socket.resume()
                socket.sendPing { [weak self] error in
                    guard error == nil else { return }
                    Task { @MainActor [weak self] in
                        guard let self,
                              self.activeLogsStreamID == streamID,
                              self.shouldConnectLogs
                        else { return }
                        self.isLogStreamConnected = true
                    }
                }

                do {
                    while !Task.isCancelled,
                          self.activeLogsStreamID == streamID,
                          self.shouldConnectLogs {
                        let message = try await socket.receive()
                        guard self.activeLogsStreamID == streamID else { break }
                        guard let data = Self.messageData(from: message),
                              let decoded = try? JSONDecoder().decode(RawLog.self, from: data)
                        else { continue }

                        backoffSeconds = 1
                        self.isLogStreamConnected = true
                        let entry = LogEntry(
                            id: UUID(),
                            timestamp: Date(),
                            level: Self.parseLogLevel(decoded.type),
                            payload: decoded.payload
                        )
                        self.logEntries.append(entry)
                        if self.logEntries.count > Self.maxLogEntries {
                            self.logEntries.removeFirst(self.logEntries.count - Self.maxLogEntries)
                        }
                    }
                    socket.cancel(with: .goingAway, reason: nil)
                } catch {
                    socket.cancel(with: .goingAway, reason: nil)
                    if self.activeLogsStreamID == streamID {
                        self.isLogStreamConnected = false
                    }
                    guard !Task.isCancelled,
                          self.activeLogsStreamID == streamID,
                          self.shouldConnectLogs
                    else { break }
                    try? await Task.sleep(for: .seconds(backoffSeconds))
                    backoffSeconds = min(backoffSeconds * 2, 15)
                }
            }
            if self?.activeLogsStreamID == streamID {
                self?.isLogStreamConnected = false
            }
        }
    }

    private func stopLogsStream() {
        activeLogsStreamID = nil
        logsTask?.cancel()
        logsTask = nil
        isLogStreamConnected = false
    }

    // MARK: - 解析辅助

    private nonisolated static func messageData(from message: URLSessionWebSocketTask.Message) -> Data? {
        switch message {
        case .data(let data): data
        case .string(let text): Data(text.utf8)
        @unknown default: nil
        }
    }

    private nonisolated static func parseLogLevel(_ raw: String) -> LogLevelFilter {
        switch raw.lowercased() {
        case "debug": .debug
        case "info": .info
        case "warning", "warn": .warning
        case "error", "fatal": .error
        default: .info
        }
    }
}
