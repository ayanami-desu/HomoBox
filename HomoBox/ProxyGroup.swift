//
//  ProxyGroup.swift
//  HomoBox
//

import Foundation

/// 菜单中展示的策略组
nonisolated struct ProxyGroup: Identifiable, Equatable {
    struct Member: Identifiable, Equatable {
        var name: String
        /// 最近一次测速结果，0 表示超时，nil 表示未测速
        var delay: Int?

        var id: String { name }

        var delayText: String? {
            switch delay {
            case nil: nil
            case 0: String(localized: "Timeout")
            case let delay?: "\(delay)ms"
            }
        }
    }

    private struct DelayKey: Hashable {
        var name: String
        var testURL: String?
    }

    private enum CachedDelay {
        case missing
        case value(Int)

        var value: Int? {
            switch self {
            case .missing: nil
            case .value(let ms): ms
            }
        }
    }

    private static let selectableGroupTypes: Set<String> = ["Selector", "URLTest", "Fallback"]

    /// 菜单中展示的策略组
    var name: String
    var type: String
    var now: String?
    var testURL: String?
    var members: [Member]
    /// mihomo 允许手动切换 Selector/URLTest/Fallback
    var isSelectable: Bool

    var isAuto: Bool { type == "URLTest" || type == "Fallback" || type == "LoadBalance" }
    var selectedMember: Member? { now.flatMap { n in members.first { $0.name == n } } }

    var id: String { name }

    /// 参考 clash-verge-rev 的托盘菜单：按 GLOBAL 中的顺序（即配置文件顺序）排列，
    /// 全局模式只显示 GLOBAL，其余情况显示除 GLOBAL 外未隐藏的策略组
    static func list(from proxies: [String: CoreController.Proxy], mode: ProxyMode) -> [ProxyGroup] {
        let global = "GLOBAL"
        let names: [String]
        if mode == .global {
            names = [global]
        } else {
            let ordered = proxies[global]?.all ?? []
            let orderedSet = Set(ordered)
            let rest = proxies.keys.filter { !orderedSet.contains($0) }.sorted()
            names = (ordered + rest).filter { $0 != global }
        }

        var delayCache: [DelayKey: CachedDelay] = [:]
        return names.compactMap { name in
            guard let proxy = proxies[name], let all = proxy.all, !all.isEmpty, proxy.hidden != true else { return nil }
            let members = all.map { Member(name: $0, delay: delay(of: $0, testURL: proxy.testUrl, in: proxies, cache: &delayCache)) }
            let isSelectable = selectableGroupTypes.contains(proxy.type)
            let testURL = proxy.testUrl.flatMap { $0.isEmpty ? nil : $0 }
            return ProxyGroup(name: name, type: proxy.type, now: proxy.now, testURL: testURL, members: members, isSelectable: isSelectable)
        }
    }

    /// 沿嵌套策略组的 now 指针解析出实际出站节点名称及其所属测速 URL
    static func resolveDelayTarget(
        for name: String,
        groupTestURL: String?,
        in proxies: [String: CoreController.Proxy]
    ) -> (targetName: String, testURL: String?, reachedLeaf: Bool) {
        var current = name
        var currentTestURL = groupTestURL
        for _ in 0..<8 {
            guard let proxy = proxies[current] else {
                return (current, currentTestURL, false)
            }
            guard proxy.all != nil, let now = proxy.now, !now.isEmpty, now != current else {
                return (current, currentTestURL, true)
            }
            // 嵌套策略组中的节点由该组按自己的 URL 测速
            if let url = proxy.testUrl, !url.isEmpty {
                currentTestURL = url
            }
            current = now
        }
        return (current, currentTestURL, false)
    }

    /// 内核不会为策略组记录延迟，沿 now 找到实际选中的节点。
    /// 内核按测速 URL 分别记录延迟，优先取所在策略组 URL 下的结果，再退回默认记录
    private static func delay(
        of name: String,
        testURL: String?,
        in proxies: [String: CoreController.Proxy],
        cache: inout [DelayKey: CachedDelay]
    ) -> Int? {
        let initialKey = DelayKey(name: name, testURL: testURL)
        if let cached = cache[initialKey] {
            return cached.value
        }

        let (targetName, resolvedTestURL, reachedLeaf) = resolveDelayTarget(
            for: name,
            groupTestURL: testURL,
            in: proxies
        )
        var resolved: Int?
        if reachedLeaf, let leafProxy = proxies[targetName] {
            resolved = Self.extractDelay(from: leafProxy, testURL: resolvedTestURL)
        }
        // 叶子节点尚无测速记录时，回退读取该策略组自身通过 /group/{group}/delay 或 /proxies/{group}/delay 记录的延迟
        if resolved == nil, targetName != name, let directProxy = proxies[name] {
            resolved = Self.extractDelay(from: directProxy, testURL: testURL ?? resolvedTestURL)
        }

        cache[initialKey] = resolved.map(CachedDelay.value) ?? CachedDelay.missing
        return resolved
    }

    private static func extractDelay(from proxy: CoreController.Proxy, testURL: String?) -> Int? {
        let history = testURL
            .flatMap { proxy.extra?[$0]?.history }
            .flatMap { $0.isEmpty ? nil : $0 }
            ?? proxy.history
        return history?.last?.delay
    }
}
