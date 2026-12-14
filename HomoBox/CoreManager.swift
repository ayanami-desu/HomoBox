//
//  CoreManager.swift
//  HomoBox
//

import AppKit
import Observation

/// 管理 mihomo 内核进程，设置变化时通过 RESTful API 热重载或重启同步
@Observable
final class CoreManager {
    enum Status {
        case stopped
        case starting
        case running
        case failed

        var title: String {
            switch self {
            case .stopped: String(localized: "Stopped")
            case .starting: String(localized: "Starting")
            case .running: String(localized: "Running")
            case .failed: String(localized: "Failed to Start")
            }
        }
    }

    private(set) var status: Status = .stopped {
        didSet {
            guard status != oldValue else { return }
            if status == .running {
                if startedAt == nil {
                    startedAt = Date()
                }
                lastPrimaryNetwork = networkMonitor?.state ?? PrimaryNetworkState()
                if dnsMonitor?.servers != loadedDNSServers {
                    systemDNSDidChange()
                }
                startSync()
            } else {
                stopSync()
                cancelNetworkRecovery()
                startedAt = nil
                proxies = [:]
                proxyProviderByName = [:]
                testingProxies = []
                testingGroups = []
                runtimeConfig = nil
            }
        }
    }

    var mode: ProxyMode {
        didSet {
            guard mode != oldValue else { return }
            UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
            updateProxyGroups()
            // 从内核同步来的修改无需再推回内核
            guard !isSyncing else { return }
            enqueue { await self.patch(["mode": self.mode.rawValue]) }
        }
    }

    /// 通过 setTunEnabled(_:) 修改，授权失败时会被关闭
    private(set) var isTunEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isTunEnabled, forKey: Self.tunKey)
        }
    }

    /// 是否把系统代理指向内核，通过 setSystemProxyEnabled(_:) 修改，未配置可用代理端口时会被关闭
    private(set) var isSystemProxyEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSystemProxyEnabled, forKey: Self.systemProxyKey)
        }
    }

    /// 是否启用 IPv6，通过 setIPv6Enabled(_:) 修改
    private(set) var isIPv6Enabled: Bool {
        didSet {
            UserDefaults.standard.set(isIPv6Enabled, forKey: Self.ipv6Key)
        }
    }

    /// 内核正在使用的配置，即最近一次成功传入内核的内容
    private(set) var runtimeConfig: String?

    /// 菜单中可快捷切换的策略组，随 proxies 和 mode 更新
    private(set) var proxyGroups: [ProxyGroup] = []

    let controller = CoreController.load()

    /// 正在更新面板
    private(set) var isUpdatingPanel = false

    /// 正在更新内核
    private(set) var isUpdatingCore = false

    /// 正在测延迟的节点或成员名称
    private(set) var testingProxies: Set<String> = []

    /// 正在执行全量测速的策略组名称
    private(set) var testingGroups: Set<String> = []

    /// 内核进入运行状态的时间，停止或重启后重置
    private(set) var startedAt: Date?

    /// 当前内核监听的本地代理端口（只读）
    var currentProxyPorts: ProxyPorts? { proxyPorts }

    /// 内核托管的面板地址
    private var panelURL: URL { controller.panelURL(uiName: uiName) }

    private var uiName: String?

    @ObservationIgnored private var proxies: [String: CoreController.Proxy] = [:] {
        didSet { updateProxyGroups() }
    }
    /// 外部代理提供者中的节点名 → 所属 provider 名，用于调用 /providers/proxies/{provider}/{node}/healthcheck
    @ObservationIgnored private var proxyProviderByName: [String: String] = [:]

    @ObservationIgnored private var profileURL: URL?
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var operation: Task<Void, Never>?
    @ObservationIgnored private var isApplyScheduled = false
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var dnsMonitor: SystemDNSMonitor?
    /// 内核最近一次加载配置时的系统 DNS 服务器
    @ObservationIgnored private var loadedDNSServers: [String] = []
    @ObservationIgnored private var isSleeping = false
    @ObservationIgnored private var networkMonitor: SystemNetworkMonitor?
    @ObservationIgnored private var lastPrimaryNetwork = PrimaryNetworkState()
    @ObservationIgnored private var needsNetworkRecovery = false
    @ObservationIgnored private var recoveryGeneration: UInt64 = 0
    @ObservationIgnored private var networkRecoveryTask: Task<Void, Never>?
    /// 菜单展开期间才会在后台定时同步中刷新 /proxies
    @ObservationIgnored private var isMenuOpen = false
    /// 内核监听的代理端口，混合端口同时服务 HTTP 和 SOCKS
    @ObservationIgnored private var proxyPorts: ProxyPorts?
    /// 已写入系统代理的端口，端口不变时不再重复设置
    @ObservationIgnored private var appliedProxyPorts: ProxyPorts?
    @ObservationIgnored private static let syncInterval = Duration.seconds(3)
    @ObservationIgnored private static let networkSettleInterval = Duration.milliseconds(1500)
    @ObservationIgnored private static let modeKey = "proxyMode"
    @ObservationIgnored private static let tunKey = "tunEnabled"
    @ObservationIgnored private static let systemProxyKey = "systemProxyEnabled"
    @ObservationIgnored private static let ipv6Key = "ipv6Enabled"

    private var config: CoreConfig {
        CoreConfig(
            mode: mode,
            isTunEnabled: isTunEnabled,
            isIPv6Enabled: isIPv6Enabled,
            controller: controller
        )
    }

    init(profileStore: ProfileStore) {
        mode = UserDefaults.standard.string(forKey: Self.modeKey).flatMap(ProxyMode.init) ?? .rule
        isTunEnabled = UserDefaults.standard.bool(forKey: Self.tunKey)
        isSystemProxyEnabled = UserDefaults.standard.bool(forKey: Self.systemProxyKey)
        isIPv6Enabled = UserDefaults.standard.bool(forKey: Self.ipv6Key)

        Notifier.setUp()

        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                if let process = self?.process {
                    // 先移除引用并清空回调，避免把应用退出时的主动停止误报为内核异常退出
                    self?.process = nil
                    self?.status = .stopped
                    process.terminationHandler = nil
                    process.terminate()
                }
                // 异步恢复可能来不及执行，退出前同步完成
                SystemProxy.restoreIfNeeded()
            }
        }

        dnsMonitor = SystemDNSMonitor { [weak self] in
            self?.systemDNSDidChange()
        }

        networkMonitor = SystemNetworkMonitor { [weak self] state in
            self?.primaryNetworkDidChange(state)
        }

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.systemWillSleep()
            }
        }
        workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.systemDidWake()
            }
        }

        // 上次异常退出可能遗留了未恢复的系统代理设置
        if !isSystemProxyEnabled, SystemProxy.hasBackup {
            enqueue { await self.restoreSystemProxy() }
        }

        observeSelection(of: profileStore)
    }

    /// 跟随选中的配置启动或切换内核；Observations 需要 macOS 26，这里用 withObservationTracking 逐次重新订阅
    private func observeSelection(of profileStore: ProfileStore) {
        let profile = withObservationTracking {
            profileStore.selected
        } onChange: { [weak self, weak profileStore] in
            // onChange 在属性修改前调用，到下一轮再读取新值
            Task { @MainActor [self, profileStore] in
                guard let self, let profileStore else { return }
                self.observeSelection(of: profileStore)
            }
        }
        select(profile)
    }

    /// TUN 会影响入站或 DNS 覆写，需要以完整配置重新加载
    func setTunEnabled(_ enabled: Bool) {
        guard enabled != isTunEnabled else { return }
        isTunEnabled = enabled
        scheduleApply()
    }

    /// 切换 IPv6 开关，重新渲染并加载配置
    func setIPv6Enabled(_ enabled: Bool) {
        guard enabled != isIPv6Enabled else { return }
        isIPv6Enabled = enabled
        scheduleApply()
    }

    /// 打开时把系统代理指向内核端口，关闭时恢复原有设置；内核未运行时等启动后再应用
    func setSystemProxyEnabled(_ enabled: Bool) {
        guard enabled != isSystemProxyEnabled else { return }
        isSystemProxyEnabled = enabled
        enqueue {
            if enabled {
                await self.syncProxySettings()
            } else {
                await self.restoreSystemProxy()
            }
        }
    }

    /// 同时关闭网卡代理与系统代理
    func disableProxies() {
        setTunEnabled(false)
        setSystemProxyEnabled(false)
    }

    /// 重新生成配置并应用，例如修改覆写之后
    func reload() {
        guard profileURL != nil else { return }
        scheduleApply()
    }

    /// 手动重启，例如放入内核文件之后
    func restart() {
        enqueue { await self.start() }
    }

    /// 从 GitHub Releases 检查并更新 mihomo 内核，下载与校验期间保持现有内核运行
    func updateCore(currentVersion: String?) {
        guard !isUpdatingCore else { return }
        isUpdatingCore = true
        let ports = proxyPorts

        Task {
            defer { isUpdatingCore = false }
            let release: CoreUpdater.Release
            let stagedURL: URL
            do {
                release = try await CoreUpdater.latestRelease(proxyPorts: ports)
                if currentVersion == release.version {
                    Notifier.post(
                        id: "coreUpdate",
                        title: "Core Up to Date",
                        body: "mihomo \(release.version)"
                    )
                    return
                }
                stagedURL = try await CoreUpdater.downloadAndStage(release, proxyPorts: ports)
            } catch {
                Notifier.post(id: "coreUpdate", title: "Failed to Update Core", body: error.localizedDescription)
                return
            }

            await enqueue {
                let shouldRestart = (self.status == .running || self.status == .starting)
                    && self.profileURL != nil
                await self.stop()
                do {
                    let backupURL = try CoreUpdater.installStaged(stagedURL)
                    if shouldRestart {
                        let started = await self.start()
                        if !started {
                            CoreUpdater.restoreBackup(backupURL)
                            await self.start()
                            Notifier.post(
                                id: "coreUpdate",
                                title: "Failed to Update Core",
                                body: Self.lastLogError() ?? String(localized: "The core exited unexpectedly")
                            )
                            return
                        }
                    }
                    CoreUpdater.removeBackup(backupURL)
                    Notifier.post(
                        id: "coreUpdate",
                        title: "Core Updated",
                        body: "mihomo \(release.version)"
                    )
                } catch {
                    try? FileManager.default.removeItem(at: stagedURL)
                    if shouldRestart {
                        await self.start()
                    }
                    Notifier.post(id: "coreUpdate", title: "Failed to Update Core", body: error.localizedDescription)
                }
            }.value
        }
    }

    /// 退出或重启应用前串行停止当前内核并恢复系统代理
    func stopForExit() async {
        await enqueue { await self.stop() }.value
    }

    /// 切换策略组选中的节点，先更新菜单再同步给内核
    func selectProxy(_ name: String, in group: String) {
        guard let index = proxyGroups.firstIndex(where: { $0.name == group }) else { return }
        proxyGroups[index].now = name
        enqueue {
            guard self.status == .running else { return }
            do {
                try await self.controller.selectProxy(name, in: group)
            } catch {
                Notifier.post(id: "proxy", title: "Failed to Switch Proxy", body: error.localizedDescription)
            }
            await self.refreshProxies()
        }
    }

    /// 通知内核管理器菜单是否打开：仅在菜单打开期间定时刷新 /proxies，打开时立即拉取一次
    func setMenuOpen(_ open: Bool) {
        guard isMenuOpen != open else { return }
        isMenuOpen = open
        guard open, status == .running else { return }
        enqueue { await self.refreshProxies() }
    }

    /// 测试指定节点或嵌套策略组当前出口的延迟，自动区分普通节点与 proxy-provider 节点
    func testProxyDelay(_ memberName: String, in groupName: String) {
        guard status == .running, !testingProxies.contains(memberName) else { return }
        let groupTestURL = proxyGroups.first { $0.name == groupName }?.testURL
        let (targetName, resolvedTestURL, reachedLeaf) = ProxyGroup.resolveDelayTarget(
            for: memberName,
            groupTestURL: groupTestURL,
            in: proxies
        )
        let testURL = resolvedTestURL ?? "https://www.gstatic.com/generate_204"
        let providerName = proxyProviderByName[targetName]
        // 若既不在 /proxies 也不在 proxy-providers 中，退回直接测试成员名本身（如策略组）
        let requestTarget = (reachedLeaf || providerName != nil || proxies[targetName] != nil) ? targetName : memberName
        let trackedNames: Set<String> = [memberName, requestTarget]
        for name in trackedNames {
            testingProxies.insert(name)
        }

        Task {
            defer {
                for name in trackedNames {
                    testingProxies.remove(name)
                }
            }
            guard let delay = await measureDelay(
                targetName: requestTarget,
                providerName: providerName,
                testURL: testURL
            ) else { return }
            guard status == .running else { return }
            recordDelay(delay, for: requestTarget, customTestURL: resolvedTestURL)
            if memberName != requestTarget {
                recordDelay(delay, for: memberName, customTestURL: groupTestURL)
            }
            enqueue { await self.refreshProxies() }
        }
    }

    /// 使用 mihomo 原生 /group/{group}/delay 一次并发测试策略组全部成员（完整支持 proxy-providers 与嵌套策略组）
    func testAllProxies(in groupName: String) {
        guard status == .running,
              !testingGroups.contains(groupName),
              let group = proxyGroups.first(where: { $0.name == groupName })
        else { return }

        let groupTestURL = group.testURL
        let testURL = groupTestURL ?? "https://www.gstatic.com/generate_204"
        let memberNames = group.members.map(\.name)
        guard !memberNames.isEmpty else { return }

        testingGroups.insert(groupName)
        for memberName in memberNames {
            testingProxies.insert(memberName)
        }

        let controller = self.controller
        Task {
            defer {
                testingGroups.remove(groupName)
                for memberName in memberNames {
                    testingProxies.remove(memberName)
                }
            }

            do {
                let delays = try await controller.groupDelay(groupName, url: testURL)
                guard status == .running else { return }
                for memberName in memberNames {
                    let delay = delays[memberName] ?? 0
                    recordDelay(delay, for: memberName, customTestURL: groupTestURL)
                    let (targetName, resolvedTestURL, reachedLeaf) = ProxyGroup.resolveDelayTarget(
                        for: memberName,
                        groupTestURL: groupTestURL,
                        in: proxies
                    )
                    if reachedLeaf, targetName != memberName {
                        recordDelay(delay, for: targetName, customTestURL: resolvedTestURL)
                    }
                }
            } catch CoreControllerError.badStatus {
                // 组内所有节点均超时时 mihomo 返回 504，标记全部成员为超时
                guard status == .running else { return }
                for memberName in memberNames {
                    recordDelay(0, for: memberName, customTestURL: groupTestURL)
                }
            } catch {
                NSLog("策略组测速失败（\(groupName)）：\(error)")
                return
            }

            guard status == .running else { return }
            enqueue { await self.refreshProxies() }
        }
    }

    /// 测试主策略组当前选中出口节点的延迟
    func testPrimaryGroupDelay() {
        guard status == .running,
              let primary = proxyGroups.first,
              let current = primary.now,
              !current.isEmpty
        else { return }
        testProxyDelay(current, in: primary.name)
    }

    /// 立即串行执行一次同步，刷新内核配置与策略组
    func refreshNow() {
        enqueue {
            guard self.status == .running else { return }
            await self.syncConfigs()
            await self.refreshProxies()
        }
    }

    private func measureDelay(targetName: String, providerName: String?, testURL: String) async -> Int? {
        await Self.measureDelay(
            controller: controller,
            targetName: targetName,
            providerName: providerName,
            testURL: testURL
        )
    }

    private nonisolated static func measureDelay(
        controller: CoreController,
        targetName: String,
        providerName: String?,
        testURL: String
    ) async -> Int? {
        do {
            if let providerName {
                return try await controller.providerProxyDelay(targetName, in: providerName, url: testURL)
            }
            return try await controller.proxyDelay(targetName, url: testURL)
        } catch CoreControllerError.badStatus {
            return 0
        } catch {
            NSLog("节点测速失败（\(targetName)）：\(error)")
            return nil
        }
    }

    private func recordDelay(_ delay: Int, for targetName: String, customTestURL: String?) {
        guard var proxy = proxies[targetName] else { return }
        let entry = CoreController.Proxy.History(delay: delay)
        if let customTestURL {
            var extra = proxy.extra ?? [:]
            extra[customTestURL] = CoreController.Proxy.Extra(history: [entry])
            proxy.extra = extra
        } else {
            proxy.history = [entry]
        }
        proxies[targetName] = proxy
    }

    /// 关闭当前所有连接，例如切换节点后让旧连接立即走新节点
    func closeAllConnections() {
        enqueue {
            guard self.status == .running else { return }
            do {
                try await self.controller.closeAllConnections()
            } catch {
                Notifier.post(id: "connections", title: "Failed to Close Connections", body: error.localizedDescription)
            }
        }
    }

    /// 打开面板，面板文件不存在时先下载
    func openPanel() {
        guard !isUpdatingPanel else { return }
        guard !FileManager.default.fileExists(atPath: panelIndexURL.path) else {
            NSWorkspace.shared.open(panelURL)
            return
        }
        downloadPanel(failureTitle: "Failed to Download Dashboard") {
            NSWorkspace.shared.open(self.panelURL)
        }
    }

    /// 重新下载面板
    func updatePanel() {
        downloadPanel(failureTitle: "Failed to Update Dashboard") {
            Notifier.post(id: "panel", title: "Dashboard Updated", body: String(localized: "Reload the dashboard page in your browser to use the new version."))
        }
    }

    private func downloadPanel(failureTitle: LocalizedStringResource, then completion: @escaping () -> Void) {
        guard !isUpdatingPanel else { return }
        isUpdatingPanel = true

        Task {
            defer { isUpdatingPanel = false }
            do {
                try await controller.upgradeUI()
                completion()
            } catch {
                Notifier.post(id: "panel", title: failureTitle, body: error.localizedDescription)
            }
        }
    }

    /// 内核工作目录中面板的入口文件，与 panelURL 对应
    private var panelIndexURL: URL {
        var url = CoreDirectory.homeURL.appending(path: controller.uiPath, directoryHint: .isDirectory)
        if let uiName {
            url.append(path: uiName, directoryHint: .isDirectory)
        }
        return url.appending(path: "index.html", directoryHint: .notDirectory)
    }

    /// 选中的配置被删除时，内核继续运行原配置直到切换
    private func select(_ profile: Profile?) {
        guard let profile else {
            profileURL = nil
            enqueue { await self.stop() }
            return
        }
        guard !profile.isDeleted, profile.fileURL != profileURL else { return }
        profileURL = profile.fileURL
        scheduleApply()
    }

    /// 排队中的应用会读取执行时最新的配置和设置，尚未执行时不再重复排队，
    /// 使同时修改的配置与设置只重载一次
    private func scheduleApply() {
        guard !isApplyScheduled else { return }
        isApplyScheduled = true
        enqueue {
            self.isApplyScheduled = false
            await self.ensureTunPermission()
            await self.apply()
        }
    }

    /// 操作依次执行，避免启动与重载交错
    @discardableResult
    private func enqueue(_ work: @escaping () async -> Void) -> Task<Void, Never> {
        let previous = operation
        let task = Task {
            await previous?.value
            await work()
        }
        operation = task
        return task
    }

    /// 内核不会推送设置变化，运行期间定时读取，以同步在面板中做的修改
    private func startSync() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.syncInterval)
                guard let self, !Task.isCancelled else { return }
                // 等本次同步完成再计时，队列被授权对话框等阻塞时不会堆积
                await self.enqueue { await self.sync() }.value
            }
        }
    }

    private func stopSync() {
        syncTask?.cancel()
        syncTask = nil
    }

    /// 以内核当前设置为准更新并保存，之后重载、重启都会沿用；仅菜单打开时刷新策略组
    private func sync() async {
        await syncConfigs()
        if isMenuOpen {
            await refreshProxies()
        }
        await applySystemProxy(notifyOnFailure: false)
    }

    private func syncConfigs() async {
        guard status == .running else { return }
        let (mode, isTunEnabled) = (self.mode, self.isTunEnabled)
        guard let config = try? await controller.configs() else { return }
        // 请求期间本地又有修改时以本地为准，排在后面的操作会推给内核
        guard status == .running, self.mode == mode, self.isTunEnabled == isTunEnabled else { return }

        isSyncing = true
        defer { isSyncing = false }
        if let remote = ProxyMode(rawValue: config.mode.lowercased()) {
            self.mode = remote
        }
        if let tun = config.tun {
            self.isTunEnabled = tun.enable
        }
        updateProxyPorts(config)
    }

    /// 混合端口优先，同时服务 HTTP 和 SOCKS；未配置混合端口时分别取各自端口
    private func updateProxyPorts(_ config: CoreController.RuntimeConfig) {
        let mixed = config.mixedPort.flatMap { $0 > 0 ? $0 : nil }
        proxyPorts = ProxyPorts(
            http: mixed ?? config.port.flatMap { $0 > 0 ? $0 : nil },
            socks: mixed ?? config.socksPort.flatMap { $0 > 0 ? $0 : nil }
        )
    }

    /// 读取策略组并合并 proxy-providers 节点，内核未运行或请求失败时保持原样
    private func refreshProxies() async {
        guard status == .running else { return }
        async let baseTask = try? controller.proxies()
        async let providerTask = try? controller.proxyProviderProxies()
        guard let baseProxies = await baseTask, status == .running else { return }

        var merged = baseProxies
        if let providerResult = await providerTask {
            for (name, proxy) in providerResult.proxies where merged[name] == nil {
                merged[name] = proxy
            }
            proxyProviderByName = providerResult.providerByProxy
        }
        self.proxies = merged
    }

    /// 内容未变时不赋值，避免菜单无谓刷新
    private func updateProxyGroups() {
        let groups = ProxyGroup.list(from: proxies, mode: mode)
        if groups != proxyGroups {
            proxyGroups = groups
        }
    }

    private func systemDNSDidChange() {
        guard status == .running, !isSleeping else { return }
        scheduleNetworkRecovery()
    }

    private func systemWillSleep() {
        isSleeping = true
        cancelNetworkRecovery()
    }

    private func systemDidWake() {
        isSleeping = false
        guard status == .running else { return }
        lastPrimaryNetwork = networkMonitor?.state ?? PrimaryNetworkState()
        needsNetworkRecovery = true
        scheduleNetworkRecovery()
    }

    private func primaryNetworkDidChange(_ state: PrimaryNetworkState) {
        guard status == .running, !isSleeping else { return }
        let previous = lastPrimaryNetwork
        lastPrimaryNetwork = state
        guard previous.isAvailable != state.isAvailable || hasMeaningfulRouteChange(from: previous, to: state) else { return }
        needsNetworkRecovery = true
        scheduleNetworkRecovery()
    }

    /// 判断物理主路由是否发生实质切换（忽略 IPv4 稳定时的 IPv6 网关抖动）
    private func hasMeaningfulRouteChange(from previous: PrimaryNetworkState, to current: PrimaryNetworkState) -> Bool {
        if previous.ipv4Interface != current.ipv4Interface || previous.ipv4Router != current.ipv4Router {
            return true
        }
        if current.ipv4Interface == nil {
            return previous.ipv6Interface != current.ipv6Interface || previous.ipv6Router != current.ipv6Router
        }
        return isIPv6Enabled && previous.ipv6Interface != current.ipv6Interface
    }

    private func cancelNetworkRecovery() {
        recoveryGeneration &+= 1
        networkRecoveryTask?.cancel()
        networkRecoveryTask = nil
        needsNetworkRecovery = false
    }

    private func scheduleNetworkRecovery() {
        // 取消休眠中的任务不能撤回已经入队的操作，出队时还要核对代次。
        recoveryGeneration &+= 1
        networkRecoveryTask?.cancel()
        networkRecoveryTask = nil
        guard lastPrimaryNetwork.isAvailable else { return }
        let generation = recoveryGeneration
        networkRecoveryTask = Task { [weak self] in
            try? await Task.sleep(for: Self.networkSettleInterval)
            guard let self, !Task.isCancelled else { return }
            self.networkRecoveryTask = nil
            self.enqueue {
                guard self.recoveryGeneration == generation else { return }
                await self.performNetworkRecovery()
            }
        }
    }

    private func performNetworkRecovery() async {
        guard status == .running, !isSleeping, let state = networkMonitor?.state else { return }
        guard state.isAvailable, !hasMeaningfulRouteChange(from: lastPrimaryNetwork, to: state) else {
            primaryNetworkDidChange(state)
            return
        }
        guard needsNetworkRecovery else {
            let servers = dnsMonitor?.servers ?? []
            guard !servers.isEmpty, servers != loadedDNSServers else { return }
            NSLog("系统 DNS 已变化，重载内核配置")
            await apply()
            return
        }

        needsNetworkRecovery = false
        await closeAllConnectionsSilently()
        guard status == .running, !isSleeping, !needsNetworkRecovery else { return }
        if isTunEnabled {
            NSLog("主网络已稳定，重载内核配置以恢复 TUN")
            await apply()
        } else {
            do {
                try await controller.flushDNSCache()
            } catch {
                NSLog("网络恢复时刷新 DNS 缓存失败：\(error)")
            }
            guard status == .running, !isSleeping, !needsNetworkRecovery else { return }
            await syncProxySettings()
        }
    }

    private func closeAllConnectionsSilently() async {
        guard status == .running else { return }
        do {
            try await controller.closeAllConnections()
        } catch {
            NSLog("清理残留连接失败：\(error)")
        }
    }

    /// 读取内核端口，开启系统代理时指向内核
    private func syncProxySettings() async {
        guard status == .running else { return }
        await syncConfigs()
        await applySystemProxy()
    }

    /// 端口变化时才重写系统代理，避免定时同步反复修改系统设置；无可用代理端口时恢复并关闭开关
    private func applySystemProxy(notifyOnFailure: Bool = true) async {
        guard isSystemProxyEnabled, status == .running else { return }
        guard let ports = proxyPorts, ports.http != nil || ports.socks != nil else {
            NSLog("设置系统代理失败：未配置可用代理端口")
            await restoreSystemProxy()
            isSystemProxyEnabled = false
            if notifyOnFailure {
                Notifier.post(
                    id: "systemProxy",
                    title: "Failed to Set System Proxy",
                    body: String(localized: "No proxy port configured (mixed, HTTP, or SOCKS).")
                )
            }
            return
        }
        guard let service = SystemProxy.activeServiceName else { return }
        // 切换网络后需要把代理设到新的服务上
        guard ports != appliedProxyPorts || service != SystemProxy.backedUpService else { return }
        do {
            try await SystemProxy.enable(httpPort: ports.http, socksPort: ports.socks)
            appliedProxyPorts = ports
        } catch {
            NSLog("设置系统代理失败：\(error)")
            guard notifyOnFailure else { return }
            Notifier.post(id: "systemProxy", title: "Failed to Set System Proxy", body: error.localizedDescription)
        }
    }

    /// 内核停止后系统代理会指向已关闭的端口，需要恢复原有设置
    private func restoreSystemProxy() async {
        guard appliedProxyPorts != nil || SystemProxy.hasBackup else { return }
        appliedProxyPorts = nil
        do {
            try await SystemProxy.disable()
        } catch {
            NSLog("恢复系统代理失败：\(error)")
            Notifier.post(id: "systemProxy", title: "Failed to Restore System Proxy", body: error.localizedDescription)
        }
    }

    /// 运行中热重载以应用新配置，未运行时启动内核
    private func apply() async {
        guard status == .running, let profileURL else {
            await start()
            return
        }

        do {
            let rendered = try await Self.render(config, profileURL: profileURL)
            let servers = dnsMonitor?.servers ?? []
            try await controller.reloadConfigs(payload: rendered.payload)
            loadedDNSServers = servers
            uiName = rendered.uiName
            runtimeConfig = rendered.payload
            await refreshProxies()
            // 配置可能更换了代理端口
            await syncProxySettings()
        } catch {
            NSLog("重载内核配置失败：\(error)")
            Notifier.post(id: "core", title: "Failed to Load Config", body: error.localizedDescription)
        }
    }

    /// 开启 TUN 时确保内核已授权，未授权则请求一次；失败时关闭 TUN 并返回 false
    @discardableResult
    private func ensureTunPermission() async -> Bool {
        guard isTunEnabled, !TunPermission.isGranted() else { return true }
        do {
            try await TunPermission.grant()
            return true
        } catch {
            isTunEnabled = false
            if case TunPermissionError.cancelled = error {} else {
                Notifier.post(id: "tun", title: "TUN Authorization Failed", body: error.localizedDescription)
            }
            return false
        }
    }

    private func patch(_ body: [String: Any]) async {
        guard status == .running else { return }
        do {
            try await controller.patchConfigs(body)
        } catch {
            Notifier.post(id: "core", title: "Failed to Apply Core Settings", body: error.localizedDescription)
        }
    }

    @discardableResult
    private func start() async -> Bool {
        await stop()
        guard let profileURL else { return false }

        status = .starting
        do {
            guard FileManager.default.isExecutableFile(atPath: CoreDirectory.binaryURL.path) else {
                throw CoreError.binaryNotFound
            }
            // 应用被强制结束时内核不会随之退出，残留的内核会占用端口，
            // 使新内核监听失败、请求被旧内核响应
            await Self.terminateLeftovers()
            // 内核文件被替换后权限会丢失，启动前重新确认
            await ensureTunPermission()
            let rendered = try await Self.render(config, profileURL: profileURL)
            loadedDNSServers = dnsMonitor?.servers ?? []
            let process = try launch(payload: rendered.payload)
            uiName = rendered.uiName
            proxyPorts = nil
            self.process = process

            let version = try await waitUntilReady(process)
            status = .running
            runtimeConfig = rendered.payload
            await refreshProxies()
            await syncProxySettings()

            let label = version.lowercased().hasPrefix("mihomo") ? version : "mihomo \(version)"
            Notifier.post(id: "core", title: "Core Started", body: String(localized: "\(label), \(mode.title) mode"))
            return true
        } catch {
            await stop()
            status = .failed
            Notifier.post(id: "core", title: "Failed to Start Core", body: error.localizedDescription)
            return false
        }
    }

    private func stop() async {
        await restoreSystemProxy()
        guard let process else { return }
        // 先移除引用，使退出回调忽略这次主动停止
        self.process = nil
        status = .stopped
        await Self.terminate(process)
    }

    /// 通过 CLASH_CONFIG_STRING 环境变量（base64）传入配置，避免密钥和节点信息出现在进程参数中
    private func launch(payload: String) throws -> Process {
        guard CoreDirectory.createIfNeeded() else { throw CoreError.launchFailed }

        let logURL = CoreDirectory.logURL
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let log = try FileHandle(forWritingTo: logURL)
        defer { try? log.close() }

        let process = Process()
        process.executableURL = CoreDirectory.binaryURL
        process.standardOutput = log
        process.standardError = log

        var environment = ProcessInfo.processInfo.environment
        environment["CLASH_CONFIG_STRING"] = Data(payload.utf8).base64EncodedString()
        process.arguments = ["-d", CoreDirectory.homeURL.path]
        process.environment = environment

        process.terminationHandler = { [weak self] process in
            let pid = process.processIdentifier
            let code = process.terminationStatus
            Task { @MainActor in
                self?.processDidExit(pid: pid, code: code)
            }
        }

        do {
            try process.run()
        } catch {
            NSLog("启动内核 mihomo 失败：\(error)")
            throw CoreError.launchFailed
        }
        return process
    }

    /// 轮询 RESTful API，可访问即视为启动成功
    private func waitUntilReady(_ process: Process) async throws -> String {
        for _ in 0..<50 {
            try? await Task.sleep(for: .milliseconds(200))
            guard process.isRunning else { break }
            if let version = try? await controller.version() {
                return version
            }
        }
        if process.isRunning {
            throw CoreError.timeout
        }
        throw CoreError.exited(Self.lastLogError())
    }

    /// 运行中意外退出时提示；启动阶段的退出由 waitUntilReady 处理
    private func processDidExit(pid: Int32, code: Int32) {
        guard let process, process.processIdentifier == pid, status == .running else { return }
        self.process = nil
        status = .failed
        enqueue {
            await self.restoreSystemProxy()
        }
        Notifier.post(id: "core", title: "Core Exited", body: Self.lastLogError() ?? String(localized: "Exit code \(code)"))
    }

    @concurrent
    private nonisolated static func render(_ config: CoreConfig, profileURL: URL) async throws -> CoreConfig.Rendered {
        try config.render(profileURL: profileURL)
    }

    /// 先发送 SIGTERM 让内核清理 TUN 路由等，超时后强制结束
    private static func terminate(_ process: Process) async {
        guard process.isRunning else { return }
        await terminate(pid: process.processIdentifier) { process.isRunning }
    }

    /// 结束从内核目录启动的残留内核进程；跳过正在运行的版本读取与配置校验辅助子进程
    private static func terminateLeftovers() async {
        let binaryPath = CoreDirectory.binaryURL.path
        for pid in runningPIDs()
            where !CoreHelperProcesses.contains(pid) && executablePath(of: pid) == binaryPath {
            // 再次检查，避免读取列表与发信号之间刚被注册为辅助子进程
            guard !CoreHelperProcesses.contains(pid) else { continue }
            NSLog("结束残留的内核进程 \(pid)")
            await terminate(pid: pid) { kill(pid, 0) == 0 }
        }
    }

    private static func terminate(pid: pid_t, isRunning: () -> Bool) async {
        kill(pid, SIGTERM)
        for _ in 0..<30 where isRunning() {
            try? await Task.sleep(for: .milliseconds(100))
        }
        if isRunning() {
            kill(pid, SIGKILL)
        }
    }

    private static func runningPIDs() -> [pid_t] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        // 预留余量，两次调用之间可能有新进程
        var pids = [pid_t](repeating: 0, count: Int(count) + 32)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(filled, 0))))
    }

    private static func executablePath(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    /// 从日志中取最后一条错误
    private static func lastLogError() -> String? {
        guard let text = try? String(contentsOf: CoreDirectory.logURL, encoding: .utf8) else { return nil }
        return CoreLog.lastError(in: text)
    }
}

enum CoreError: LocalizedError {
    case binaryNotFound
    case launchFailed
    case timeout
    case exited(String?)

    var errorDescription: String? {
        switch self {
        case .binaryNotFound:
            String(localized: "Core not found. Place mihomo in the core folder.")
        case .launchFailed:
            String(localized: "Unable to run the core")
        case .timeout:
            String(localized: "Timed out waiting for the core to respond")
        case .exited(let message):
            message ?? String(localized: "The core exited unexpectedly")
        }
    }
}
