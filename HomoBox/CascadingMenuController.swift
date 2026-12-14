//
//  CascadingMenuController.swift
//  HomoBox
//
//  单页透明液态玻璃菜单栏面板控制器与窗口导航协调器
//

import AppKit
import Observation
import SwiftUI

/// 传递到独立配置管理窗口的上下文请求（选中配置、打开 YAML 编辑或预填订阅弹窗）
@Observable
final class ProfileWindowRequest {
    var profileName: String?
    var openEditTab = false
    var openAddSheet = false
    var prefillSubscriptionURL: String?
    var triggerID = UUID()
}

/// 桥接 SwiftUI App 的 OpenWindowAction，使托管在 NSPanel 中的视图也能打开独立窗口
final class WindowOpener {
    let profileRequest = ProfileWindowRequest()
    private var openWindow: OpenWindowAction?

    func bind(_ action: OpenWindowAction) {
        openWindow = action
    }

    func open(id: String) {
        openWindow?(id: id)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func openProfileManagement(
        selecting profileName: String? = nil,
        editContent: Bool = false,
        openAddSheet: Bool = false,
        prefillSubscriptionURL: String? = nil
    ) {
        profileRequest.profileName = profileName
        profileRequest.openEditTab = editContent
        profileRequest.openAddSheet = openAddSheet
        profileRequest.prefillSubscriptionURL = prefillSubscriptionURL
        profileRequest.triggerID = UUID()
        open(id: ProfileManagementView.windowID)
    }
}

/// 菜单栏面板尺寸约束：宽度固定，主体高度随当前页面内容自适应，最高 600pt
enum MenuPanelLayout {
    nonisolated static let width: CGFloat = 400
    nonisolated static let maxBodyHeight: CGFloat = 600
}

/// 菜单栏单面板与内部视图共享的交互协调器
@Observable
final class MenuPanelCoordinator {
    var pointerX: CGFloat = 0
    var isPanelOpen: Bool = false
    /// 当前页面内容所需的面板主体高度（由 MenuBarRootView 测量后上报）
    @ObservationIgnored var desiredBodyHeight: CGFloat?
    /// 由 MenuBarRootView 注册：处于二级页时出栈并返回 true；处于根页时返回 false 由控制器关闭面板
    @ObservationIgnored var onEscape: (() -> Bool)?
    @ObservationIgnored var onPanelClose: (() -> Void)?
    @ObservationIgnored weak var controller: MenuPanelController?

    func updateDesiredBodyHeight(_ height: CGFloat) {
        guard desiredBodyHeight != height else { return }
        desiredBodyHeight = height
        controller?.updatePanelBodyHeight()
    }

    func closePanel() {
        controller?.closePanel()
    }

    func openAppWindow(id: String) {
        controller?.openAppWindow(id: id)
    }

    func openProfileManagement(
        selecting profileName: String? = nil,
        editContent: Bool = false,
        openAddSheet: Bool = false,
        prefillSubscriptionURL: String? = nil
    ) {
        controller?.openProfileManagement(
            selecting: profileName,
            editContent: editContent,
            openAddSheet: openAddSheet,
            prefillSubscriptionURL: prefillSubscriptionURL
        )
    }
}

/// 管理状态栏图标与唯一无边框透明单 NSPanel（宽 400pt、高度随页面内容自适应最高 600pt）：
/// - 气泡尖对准状态栏图标，主体限制在屏幕可见区域内
/// - 不加 .nonactivatingPanel 以支持面板内搜索框正常输入，Esc 逐级返回并在根页关闭，点击外部自动关闭
final class MenuPanelController {
    private static let shadowInset: CGFloat = 28
    private static let screenPadding: CGFloat = 8
    private static let statusBarGap: CGFloat = 2

    private let core: CoreManager
    private let monitor: CoreMonitor
    private let profileStore: ProfileStore
    private let coreVersion: CoreVersionMonitor
    private let launchAtLogin: LaunchAtLogin
    private let windowOpener: WindowOpener
    private let coordinator = MenuPanelCoordinator()

    private var statusItem: NSStatusItem?
    private var panel: MenuPanel?
    private var globalMouseMonitor: Any?
    private var localEventMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var resignActiveObserver: NSObjectProtocol?

    init(
        core: CoreManager,
        monitor: CoreMonitor,
        profileStore: ProfileStore,
        coreVersion: CoreVersionMonitor,
        launchAtLogin: LaunchAtLogin,
        windowOpener: WindowOpener
    ) {
        self.core = core
        self.monitor = monitor
        self.profileStore = profileStore
        self.coreVersion = coreVersion
        self.launchAtLogin = launchAtLogin
        self.windowOpener = windowOpener
        self.coordinator.controller = self

        // 等待 NSApplication 初始化完成后挂载状态栏图标
        Task { @MainActor [weak self] in
            self?.setUpStatusItem()
        }
    }

    private func setUpStatusItem() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePanel(_:))
            button.setAccessibilityLabel("HomoBox")
        }
        statusItem = item
        observeIconState()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }

        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // 仅当无系统模态弹窗（如文件选择/保存对话框）时在失活后自动收起面板
                guard NSApp.modalWindow == nil else { return }
                self?.closePanel()
            }
        }
    }

    /// 随 TUN 开关自动更新状态栏模板图标
    private func observeIconState() {
        let isTunEnabled = withObservationTracking {
            core.isTunEnabled
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeIconState()
            }
        }

        let resource: ImageResource = isTunEnabled ? .menuBarIconTun : .menuBarIcon
        let image = NSImage(resource: resource)
        image.isTemplate = true
        statusItem?.button?.image = image
    }

    @objc private func togglePanel(_ sender: AnyObject?) {
        if coordinator.isPanelOpen {
            closePanel()
        } else {
            openPanel()
        }
    }

    private var maxBodyHeight = MenuPanelLayout.maxBodyHeight

    private var windowHeight: CGFloat {
        let bodyHeight = min(coordinator.desiredBodyHeight ?? maxBodyHeight, maxBodyHeight)
        return bodyHeight + LGPanelBubble.tipHeight + Self.shadowInset
    }

    func openPanel() {
        guard let button = statusItem?.button, let buttonWindow = button.window else { return }
        let buttonScreenRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let visibleFrame = visibleScreenFrame(for: buttonScreenRect)

        let tipY = min(visibleFrame.maxY, buttonScreenRect.minY) - Self.statusBarGap
        let availableHeight = tipY - visibleFrame.minY - Self.screenPadding
        maxBodyHeight = max(0, min(MenuPanelLayout.maxBodyHeight, availableHeight - LGPanelBubble.tipHeight))
        let windowSize = NSSize(
            width: MenuPanelLayout.width + Self.shadowInset * 2,
            height: windowHeight
        )

        let panel = ensurePanel(size: windowSize)

        let preferredContentX = buttonScreenRect.midX - MenuPanelLayout.width / 2
        let contentX = clamp(
            preferredContentX,
            min: visibleFrame.minX + Self.screenPadding,
            max: visibleFrame.maxX - MenuPanelLayout.width - Self.screenPadding
        )
        coordinator.pointerX = buttonScreenRect.midX - contentX
        let frameOrigin = NSPoint(x: contentX - Self.shadowInset, y: tipY - windowSize.height)
        panel.setFrame(NSRect(origin: frameOrigin, size: windowSize), display: true)

        coordinator.isPanelOpen = true
        updatePanelBodyHeight()
        core.setMenuOpen(true)
        monitor.setPanelOpen(true)
        button.highlight(true)

        // 必须在展示窗口前调用 activate(ignoringOtherApps: true)，否则后台菜单栏应用无法从其他前台 App
        // 接管激活态，会导致首帧 Liquid Glass 退化为灰暗的 Inactive 状态
        NSApplication.shared.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeMain()
        installMonitors()
    }

    func closePanel() {
        guard coordinator.isPanelOpen || panel?.isVisible == true else { return }
        panel?.orderOut(nil)
        statusItem?.button?.highlight(false)
        coordinator.isPanelOpen = false
        core.setMenuOpen(false)
        monitor.setPanelOpen(false)
        coordinator.onPanelClose?()
        removeMonitors()
    }

    /// 按 MenuBarRootView 上报的内容高度调整已打开面板的高度，保持顶部气泡尖位置不动
    func updatePanelBodyHeight() {
        guard let panel, coordinator.isPanelOpen else { return }
        let windowHeight = self.windowHeight
        guard abs(panel.frame.height - windowHeight) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y = frame.maxY - windowHeight
        frame.size.height = windowHeight
        panel.setFrame(frame, display: true)
    }

    func openAppWindow(id: String) {
        closePanel()
        windowOpener.open(id: id)
    }

    func openProfileManagement(
        selecting profileName: String? = nil,
        editContent: Bool = false,
        openAddSheet: Bool = false,
        prefillSubscriptionURL: String? = nil
    ) {
        closePanel()
        windowOpener.openProfileManagement(
            selecting: profileName,
            editContent: editContent,
            openAddSheet: openAddSheet,
            prefillSubscriptionURL: prefillSubscriptionURL
        )
    }

    private func ensurePanel(size: NSSize) -> MenuPanel {
        if let panel {
            return panel
        }

        let rootView = MenuBarRootView(
            core: core,
            monitor: monitor,
            profileStore: profileStore,
            coreVersion: coreVersion,
            launchAtLogin: launchAtLogin,
            coordinator: coordinator
        )
        // 顶边不留透明窗口区域，避免遮挡菜单栏图标。
        .shadow(color: Color.black.opacity(0.12), radius: 8, x: 0, y: 3)
        .padding([.horizontal, .bottom], Self.shadowInset)
        .environment(\.controlActiveState, .active)

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.frame = NSRect(origin: .zero, size: size)

        let newPanel = MenuPanel(contentRect: NSRect(origin: .zero, size: size))
        newPanel.contentView = hostingView
        self.panel = newPanel
        return newPanel
    }

    // MARK: - 全局与本地事件监听

    private func installMonitors() {
        removeMonitors()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, NSApp.modalWindow == nil else { return }
                self.closePanel()
            }
        }

        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }

            if event.type == .keyDown {
                if event.keyCode == 53 { // Escape：先通知面板内逐级返回，根页时关闭面板
                    if self.coordinator.onEscape?() == true {
                        return nil
                    }
                    self.closePanel()
                    return nil
                }
                if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                   event.charactersIgnoringModifiers?.lowercased() == "q" {
                    self.closePanel()
                    NSApplication.shared.terminate(nil)
                    return nil
                }
                return event
            }

            // 有模态面板（如文件导入/导出对话框）或弹出菜单时，不自动收起面板
            guard NSApp.modalWindow == nil else { return event }
            if let panel = self.panel, event.window?.parent === panel { return event }
            if let windowClass = event.window?.className, windowClass.contains("Menu") {
                return event
            }

            let mouseLocation = NSEvent.mouseLocation
            if !self.isPointInsidePanelOrStatusButton(mouseLocation) {
                self.closePanel()
            }
            return event
        }
    }

    private func removeMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }
    }

    private func isPointInsidePanelOrStatusButton(_ screenPoint: NSPoint) -> Bool {
        if let panel, panel.isVisible,
           panel.frame.insetBy(dx: Self.shadowInset, dy: 0).contains(screenPoint),
           screenPoint.y >= panel.frame.minY + Self.shadowInset {
            return true
        }
        if let button = statusItem?.button, let window = button.window {
            let buttonRect = window.convertToScreen(button.convert(button.bounds, to: nil))
            if buttonRect.contains(screenPoint) {
                return true
            }
        }
        return false
    }

    private func visibleScreenFrame(for rect: NSRect) -> NSRect {
        let center = NSPoint(x: rect.midX, y: rect.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main ?? NSScreen.screens.first
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func clamp(_ value: CGFloat, min minValue: CGFloat, max maxValue: CGFloat) -> CGFloat {
        guard minValue <= maxValue else { return minValue }
        return Swift.min(Swift.max(value, minValue), maxValue)
    }
}

/// 兼容旧类名引用
typealias CascadingMenuController = MenuPanelController

/// 无边框透明液态玻璃菜单窗口：使用标准 NSWindow（非 floating panel）并允许成为 key/main，
/// 确保打开首帧即获得 macOS 26 活跃态 Liquid Glass 渲染与搜索框键盘焦点
private final class MenuPanel: NSWindow {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        level = .statusBar
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
