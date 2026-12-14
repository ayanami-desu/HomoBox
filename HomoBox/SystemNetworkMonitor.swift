//
//  SystemNetworkMonitor.swift
//  HomoBox
//

import Foundation
import SystemConfiguration

/// 排除虚拟隧道后的主网络路由快照。
struct PrimaryNetworkState: Equatable {
    var ipv4Interface: String?
    var ipv4Router: String?
    var ipv6Interface: String?
    var ipv6Router: String?

    /// 是否存在可用的物理主接口路由
    var isAvailable: Bool {
        ipv4Interface != nil || ipv6Interface != nil
    }
}

/// 主路由被隧道接管时，按系统服务顺序跟踪底层网络。
final class SystemNetworkMonitor {
    private static let keys = ["State:/Network/Global/IPv4", "State:/Network/Global/IPv6",
                               "Setup:/Network/Global/IPv4", "Setup:/Network/Global/IPv6"]
    private static let patterns = ["State:/Network/Service/[^/]+/IPv[46]"]

    private let onChange: (PrimaryNetworkState) -> Void
    private var store: SCDynamicStore?
    private var source: CFRunLoopSource?

    /// 回调在主线程执行
    init(onChange: @escaping (PrimaryNetworkState) -> Void) {
        self.onChange = onChange

        var context = SCDynamicStoreContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let callback: SCDynamicStoreCallBack = { _, _, info in
            guard let info else { return }
            let monitor = Unmanaged<SystemNetworkMonitor>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated {
                monitor.onChange(monitor.state)
            }
        }
        guard let store = SCDynamicStoreCreate(nil, "HomoBox" as CFString, callback, &context),
              SCDynamicStoreSetNotificationKeys(store, Self.keys as CFArray, Self.patterns as CFArray),
              let source = SCDynamicStoreCreateRunLoopSource(nil, store, 0)
        else {
            NSLog("监听系统主网络状态失败")
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.store = store
        self.source = source
    }

    deinit {
        if let source {
            CFRunLoopSourceInvalidate(source)
        }
    }

    /// 读取当前的物理主网络接口与网关，无可用网络时各字段均为 nil
    var state: PrimaryNetworkState {
        guard let store,
              let snapshot = SCDynamicStoreCopyMultiple(store, Self.keys as CFArray, Self.patterns as CFArray) as? [String: [String: Any]]
        else { return PrimaryNetworkState() }
        let v4 = Self.route(in: snapshot, family: "IPv4")
        let v6 = Self.route(in: snapshot, family: "IPv6")
        return PrimaryNetworkState(ipv4Interface: v4?.interface, ipv4Router: v4?.router,
                                   ipv6Interface: v6?.interface, ipv6Router: v6?.router)
    }

    private static func route(in snapshot: [String: [String: Any]], family: String) -> (interface: String, router: String?)? {
        func physical(_ name: String) -> Bool {
            !name.isEmpty && !["utun", "tun", "tap", "ipsec", "ppp", "gif", "stf", "lo"].contains(where: name.hasPrefix)
        }
        let global = snapshot["State:/Network/Global/\(family)"]
        if let name = global?["PrimaryInterface"] as? String, physical(name) {
            return (name, global?["Router"] as? String)
        }
        // 不能把隧道当成断网，否则 TUN 重建会触发下一轮恢复。
        let order = snapshot["Setup:/Network/Global/\(family)"]?["ServiceOrder"] as? [String]
            ?? snapshot["Setup:/Network/Global/IPv4"]?["ServiceOrder"] as? [String] ?? []
        for id in order {
            guard let service = snapshot["State:/Network/Service/\(id)/\(family)"],
                  let name = service["InterfaceName"] as? String, physical(name),
                  let router = service["Router"] as? String, !router.isEmpty else { continue }
            return (name, router)
        }
        return nil
    }
}
