//
//  HomoBoxApp.swift
//  HomoBox
//

import SwiftUI

nonisolated enum ProxyMode: String, CaseIterable, Identifiable, Codable {
    case rule
    case global
    case direct

    var id: Self { self }

    var title: String {
        switch self {
        case .rule: String(localized: "Rule")
        case .global: String(localized: "Global")
        case .direct: String(localized: "Direct")
        }
    }
}

enum AppAppearance: String {
    case system, light, dark

    static let key = "appAppearance"

    func apply() {
        let appearance: NSAppearance? = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        NSApplication.shared.appearance = appearance
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// 应用内主动重启时跳过退出确认弹窗
    static var isRestarting = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // 注销、关机等由系统发出的退出请求或主动重启不弹窗，避免阻塞
        if Self.isRestarting
            || NSAppleEventManager.shared().currentAppleEvent?.eventID == kAEQuitApplication {
            return .terminateNow
        }

        NSApplication.shared.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = String(localized: "Are you sure you want to quit HomoBox?")
        alert.informativeText = String(localized: "The core will stop running after quitting.")
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    /// 先停止内核并恢复系统代理，待当前进程退出后再重新打开应用
    static func relaunch(stopping core: CoreManager) {
        guard !isRestarting else { return }
        isRestarting = true

        Task {
            await core.stopForExit()

            let pid = ProcessInfo.processInfo.processIdentifier
            let bundlePath = Bundle.main.bundleURL.path
            let process = Process()
            process.executableURL = URL(filePath: "/bin/sh")
            process.arguments = [
                "-c",
                "while kill -0 \"$1\" 2>/dev/null; do sleep 0.05; done; open \"$2\"",
                "sh",
                "\(pid)",
                bundlePath
            ]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            do {
                try process.run()
                NSApplication.shared.terminate(nil)
            } catch {
                isRestarting = false
                NSLog("重启应用失败：\(error)")
                Notifier.post(id: "relaunch", title: "Failed to Restart App", body: error.localizedDescription)
            }
        }
    }
}

@main
struct HomoBoxApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    @State private var coreVersion: CoreVersionMonitor
    @State private var launchAtLogin: LaunchAtLogin
    @State private var profileStore: ProfileStore
    @State private var core: CoreManager
    @State private var monitor: CoreMonitor
    @State private var windowOpener: WindowOpener
    @State private var menuController: MenuPanelController

    init() {
        let savedAppearance = UserDefaults.standard.string(forKey: AppAppearance.key)
        (savedAppearance.flatMap(AppAppearance.init(rawValue:)) ?? .system).apply()
        CoreDirectory.installBundledIfNeeded()
        let coreVersion = CoreVersionMonitor()
        let launchAtLogin = LaunchAtLogin()
        let profileStore = ProfileStore()
        let core = CoreManager(profileStore: profileStore)
        // 手动或自动更新正在使用的订阅后，重新加载内核
        profileStore.onUpdate = { [weak profileStore, weak core] name in
            if profileStore?.selectedName == name {
                core?.reload()
            }
        }

        let monitor = CoreMonitor(core: core)
        let windowOpener = WindowOpener()
        let menuController = MenuPanelController(
            core: core,
            monitor: monitor,
            profileStore: profileStore,
            coreVersion: coreVersion,
            launchAtLogin: launchAtLogin,
            windowOpener: windowOpener
        )

        _coreVersion = State(initialValue: coreVersion)
        _launchAtLogin = State(initialValue: launchAtLogin)
        _profileStore = State(initialValue: profileStore)
        _core = State(initialValue: core)
        _monitor = State(initialValue: monitor)
        _windowOpener = State(initialValue: windowOpener)
        _menuController = State(initialValue: menuController)
    }

    var body: some Scene {
        let _ = windowOpener.bind(openWindow)

        Window("Profiles", id: ProfileManagementView.windowID) {
            ProfileManagementView()
                .environment(core)
                .environment(profileStore)
                .environment(windowOpener.profileRequest)
        }
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("Core Log", id: CoreLogView.windowID) {
            CoreLogView()
        }
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
