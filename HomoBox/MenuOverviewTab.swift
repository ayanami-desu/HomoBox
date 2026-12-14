//
//  MenuOverviewTab.swift
//  HomoBox
//
//  Tab 1 概览页：主出口策略与代理方式切换、实时流量曲线、运行统计与按需出口 IP 检测
//

import SwiftUI

struct MenuOverviewTab: View {
    var core: CoreManager
    var monitor: CoreMonitor
    var onPush: (MenuSubRoute) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isProxyModeExpanded = false

    private var heroAccentTint: Color? {
        switch core.status {
        case .running:
            switch core.mode {
            case .rule: LG.Accent.blue
            case .global: LG.Accent.violet
            case .direct: LG.Accent.emerald
            }
        case .starting:
            LG.Accent.amber
        case .failed:
            LG.Accent.coral
        case .stopped:
            nil
        }
    }

    private var proxyModeLabel: LocalizedStringKey {
        switch (core.isTunEnabled, core.isSystemProxyEnabled) {
        case (true, true): "TUN + System Proxy"
        case (true, false): "TUN Mode"
        case (false, true): "System Proxy"
        case (false, false): "Proxy Off"
        }
    }

    private var proxyModeDotColor: Color {
        if core.isTunEnabled || core.isSystemProxyEnabled {
            return core.status == .running ? LG.Accent.emerald : LG.Accent.amber
        }
        return .secondary
    }

    /// 沿主策略组的 now 链解析出实际叶子节点与路由链路
    private struct ResolvedPrimaryEgress {
        var primaryGroup: ProxyGroup
        var displayNode: String
        var pathSubtitle: String
        var delay: Int?
        var delayText: String?
    }

    private var resolvedPrimaryEgress: ResolvedPrimaryEgress? {
        guard let primary = core.proxyGroups.first else { return nil }
        let groupsByName = Dictionary(uniqueKeysWithValues: core.proxyGroups.map { ($0.name, $0) })

        var visited: Set<String> = [primary.name]
        var path: [String] = [primary.name]
        var currentGroup = primary

        while let nextName = currentGroup.now,
              let nextGroup = groupsByName[nextName],
              !visited.contains(nextName) {
            visited.insert(nextName)
            path.append(nextName)
            currentGroup = nextGroup
        }

        let displayNode = currentGroup.now ?? String(localized: "None Selected")
        let leafMember = currentGroup.selectedMember
        let effectiveDelay = leafMember?.delay ?? primary.selectedMember?.delay
        let effectiveDelayText = leafMember?.delayText ?? primary.selectedMember?.delayText
        return ResolvedPrimaryEgress(
            primaryGroup: primary,
            displayNode: displayNode,
            pathSubtitle: path.joined(separator: " → "),
            delay: effectiveDelay,
            delayText: effectiveDelayText
        )
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: LG.Space.sm) {
                heroCard
                trafficSection
                networkTools
            }
            .padding(LG.Space.sm)
        }
        .scrollIndicators(.never)
        .lgScrollEdgeFade(top: 6, bottom: 10)
    }

    // MARK: - 主出口卡

    private var heroCard: some View {
        let resolved = core.mode == .direct ? nil : resolvedPrimaryEgress
        return LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm, accentTint: heroAccentTint) {
            VStack(alignment: .leading, spacing: LG.Space.sm) {
                HStack(spacing: LG.Space.sm) {
                    proxyModeToggleButton
                    Spacer(minLength: LG.Space.xs)
                    if let resolved {
                        let isTesting = core.testingGroups.contains(resolved.primaryGroup.name)
                            || core.testingProxies.contains(resolved.displayNode)
                            || (resolved.primaryGroup.now.map { core.testingProxies.contains($0) } ?? false)
                        Button {
                            core.testPrimaryGroupDelay()
                        } label: {
                            HStack(spacing: LG.Space.xs) {
                                if isTesting {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else if let delayText = resolved.delayText {
                                    Text(verbatim: delayText)
                                        .monospacedDigit()
                                        .foregroundStyle(LG.delayColor(for: resolved.delay))
                                    Image(systemName: "arrow.clockwise")
                                        .font(LG.Typography.micro)
                                } else {
                                    Image(systemName: "speedometer")
                                        .font(LG.Typography.micro)
                                    Text("Test")
                                }
                            }
                            .font(LG.Typography.bodySmMedium)
                            .fixedSize()
                        }
                        .buttonStyle(
                            LGCardRowButtonStyle(verticalPadding: 0, expandsWidth: false)
                        )
                        .disabled(core.status != .running || isTesting)
                        .help("Test Latency")
                    }
                }

                if isProxyModeExpanded {
                    inlineProxyModePicker
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)),
                                    removal: .opacity
                                )
                        )
                }

                primaryEgressSection(resolved)
            }
        }
    }

    private var proxyModeToggleButton: some View {
        let pillShape = Capsule(style: .continuous)

        return Button {
            withAnimation(reduceMotion ? nil : LG.Motion.disclosure) {
                isProxyModeExpanded.toggle()
            }
        } label: {
            HStack(spacing: LG.Space.xs) {
                LGStatusDot(color: proxyModeDotColor, size: 6)
                Text(proxyModeLabel)
                    .font(LG.Typography.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
                Image(systemName: "chevron.down")
                    .font(LG.Typography.micro)
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isProxyModeExpanded ? 180 : 0))
            }
            .padding(.horizontal, LG.Space.sm)
            .frame(height: LG.ControlHeight.xs)
            .background(
                pillShape.fill(
                    isProxyModeExpanded
                        ? LG.Surface.segmentTrack(for: colorScheme, reduceTransparency: reduceTransparency)
                        : LG.Surface.statusPill(for: colorScheme, reduceTransparency: reduceTransparency)
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    LG.Border.cardSubtle(for: colorScheme, contrast: colorSchemeContrast),
                    lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .animation(reduceMotion ? nil : LG.Motion.disclosure, value: isProxyModeExpanded)
    }

    private var inlineProxyModePicker: some View {
        let isAllOff = !core.isTunEnabled && !core.isSystemProxyEnabled
        let trackShape = Capsule(style: .continuous)

        return HStack(spacing: LG.Space.xs) {
            proxyOptionButton(
                title: "TUN Mode",
                isActive: core.isTunEnabled,
                accent: LG.Accent.blue
            ) {
                core.setTunEnabled(!core.isTunEnabled)
            }

            proxyOptionButton(
                title: "System Proxy",
                isActive: core.isSystemProxyEnabled,
                accent: LG.Accent.blue
            ) {
                core.setSystemProxyEnabled(!core.isSystemProxyEnabled)
            }

            proxyOptionButton(
                title: "Off",
                isActive: isAllOff,
                accent: nil
            ) {
                core.disableProxies()
                withAnimation(reduceMotion ? nil : LG.Motion.disclosure) {
                    isProxyModeExpanded = false
                }
            }
        }
        .padding(LG.Space.xs)
        .background(
            trackShape.fill(
                LG.Surface.segmentTrack(for: colorScheme, reduceTransparency: reduceTransparency)
            )
        )
        .overlay(
            trackShape.strokeBorder(
                LG.Border.cardSubtle(for: colorScheme, contrast: colorSchemeContrast),
                lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
            )
        )
        .clipShape(trackShape)
    }

    private func proxyOptionButton(
        title: LocalizedStringKey,
        isActive: Bool,
        accent: Color?,
        action: @escaping () -> Void
    ) -> some View {
        let itemShape = Capsule(style: .continuous)
        let activeFill: Color = if let accent {
            accent
        } else {
            colorScheme == .dark
                ? Color.white.opacity(reduceTransparency ? 0.28 : 0.20)
                : Color(white: 0.26)
        }

        return Button(action: action) {
            HStack(spacing: LG.Space.xs) {
                if isActive {
                    Image(systemName: "checkmark")
                        .font(LG.Typography.micro)
                }
                Text(title)
                    .font(isActive ? LG.Typography.caption : LG.Typography.captionRegular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
            }
            .foregroundStyle(isActive ? Color.white : Color.primary.opacity(0.78))
            .padding(.horizontal, LG.Space.xs)
            .frame(maxWidth: .infinity)
            .frame(height: LG.ControlHeight.xs)
            .background(
                itemShape.fill(isActive ? activeFill : Color.clear)
            )
            .overlay {
                if isActive && colorSchemeContrast == .increased {
                    itemShape.strokeBorder(
                        LG.Border.highContrastStroke(for: colorScheme),
                        lineWidth: 0.75
                    )
                }
            }
            .contentShape(itemShape)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func primaryEgressSection(_ resolved: ResolvedPrimaryEgress?) -> some View {
        if core.mode == .direct {
            VStack(alignment: .leading, spacing: 2) {
                Text("Direct")
                    .font(LG.Typography.titleHero)
                    .foregroundStyle(.primary)

                Text("All traffic bypasses proxies")
                    .font(LG.Typography.captionRegular)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, LG.Space.xs)
            .padding(.vertical, 2)
        } else if let resolved {
            Button {
                onPush(.groupDetail(resolved.primaryGroup.name))
            } label: {
                VStack(alignment: .leading, spacing: LG.Space.xs) {
                    HStack(spacing: LG.Space.xs) {
                        Text(verbatim: resolved.displayNode)
                            .font(LG.Typography.titleHero)
                            .tracking(-0.35)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer(minLength: LG.Space.xs)

                        Image(systemName: "chevron.right")
                            .font(LG.Typography.micro)
                            .foregroundStyle(.secondary)
                    }

                    Text(verbatim: resolved.pathSubtitle)
                        .font(LG.Typography.captionRegular)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(resolved.pathSubtitle)
                }
            }
            .buttonStyle(
                LGCardRowButtonStyle(
                    cornerRadius: LG.Radius.concentric(outer: LG.Radius.lg, inset: LG.Space.sm),
                    horizontalPadding: LG.Space.sm,
                    verticalPadding: LG.Space.xs
                )
            )
            .help(resolved.displayNode)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(core.status == .running ? "No Proxy Groups" : "Core Not Running")
                    .font(LG.Typography.body)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, LG.Space.xs)
            .padding(.vertical, LG.Space.xs)
        }
    }

    // MARK: - 流量与统计

    private var trafficSection: some View {
        VStack(spacing: LG.Space.sm) {
            HStack(spacing: 0) {
                rate("Download", icon: "arrow.down", color: LG.Accent.readableEmerald(for: colorScheme), bytes: monitor.downRate)
                rate("Upload", icon: "arrow.up", color: LG.Accent.violet, bytes: monitor.upRate)
            }
            LGTrafficChart(points: monitor.trafficHistory.map { ($0.down, $0.up) })
                .frame(height: 60)

            HStack(spacing: 0) {
                statistic("Uptime") {
                    if core.status == .running, let start = core.startedAt {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(verbatim: LG.formatDuration(max(0, context.date.timeIntervalSince(start))))
                        }
                    } else {
                        Text(verbatim: "—")
                    }
                }
                statDivider
                statistic("Total Download") {
                    Text(verbatim: LG.formatBytes(monitor.downloadTotal))
                }
                statDivider
                statistic("Total Upload") {
                    Text(verbatim: LG.formatBytes(monitor.uploadTotal))
                }
            }
        }
        .padding(LG.Space.sm)
    }

    private func rate(_ title: LocalizedStringKey, icon: String, color: Color, bytes: Int64) -> some View {
        let speed = LG.formatSpeed(bytes)
        return VStack(alignment: .leading, spacing: LG.Space.xs) {
            HStack(spacing: LG.Space.xs) {
                Image(systemName: icon).foregroundStyle(color)
                Text(title).foregroundStyle(.secondary)
            }
            .font(LG.Typography.caption)
            HStack(alignment: .firstTextBaseline, spacing: LG.Space.xs) {
                Text(verbatim: speed.value)
                    .font(LG.Typography.titleSm)
                    .monospacedDigit()
                Text(verbatim: speed.unit)
                    .font(LG.Typography.bodySmMedium)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(LG.Border.hairlineDivider(for: colorScheme, contrast: colorSchemeContrast))
            .frame(width: 0.5, height: LG.ControlHeight.sm)
    }

    private func statistic<Value: View>(_ title: LocalizedStringKey, @ViewBuilder value: () -> Value) -> some View {
        VStack(spacing: LG.Space.xs) {
            Text(title)
                .font(LG.Typography.captionRegular)
                .foregroundStyle(.secondary)
            value()
                .font(LG.Typography.body)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 网络工具

    private var networkTools: some View {
        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.xs) {
            VStack(spacing: 0) {
                HStack {
                    toolLabel("Current IP", icon: "globe")
                    Spacer(minLength: LG.Space.sm)
                    publicIPValueView
                }
                .padding(.horizontal, LG.Space.sm)
                .frame(height: LG.ControlHeight.md)

                LGHairlineDivider(inset: LG.Space.smMd)

                Toggle(isOn: Binding(
                    get: { core.isIPv6Enabled },
                    set: { core.setIPv6Enabled($0) }
                )) {
                    toolLabel("IPv6", icon: "network")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .padding(.horizontal, LG.Space.sm)
                .frame(height: LG.ControlHeight.md)

                LGHairlineDivider(inset: LG.Space.smMd)

                Button {
                    core.closeAllConnections()
                } label: {
                    HStack {
                        toolLabel("Close All Connections", icon: "xmark.circle")
                        Spacer()
                        if let count = monitor.activeConnectionCount {
                            Text("\(count) connections")
                                .font(LG.Typography.bodySmMedium)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .frame(height: LG.ControlHeight.md)
                }
                .buttonStyle(LGCardRowButtonStyle(verticalPadding: 0))
                .disabled(core.status != .running)
            }
        }
    }

    private func toolLabel(_ title: LocalizedStringKey, icon: String) -> some View {
        HStack(spacing: LG.Space.smMd) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: LG.ControlHeight.xs)
            Text(title)
        }
        .font(LG.Typography.bodyRegular)
    }

    @ViewBuilder
    private var publicIPValueView: some View {
        if monitor.isDetectingIP {
            HStack(spacing: LG.Space.xs) {
                ProgressView()
                    .controlSize(.mini)
                Text("Detecting…")
                    .font(LG.Typography.captionRegular)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
            }
        } else if let publicIP = monitor.publicIP {
            Button {
                monitor.detectPublicIP()
            } label: {
                Text(verbatim: publicIP.displayText)
                    .font(LG.Typography.caption)
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
            }
            .buttonStyle(.plain)
            .help("Click to Detect")
        } else if let error = monitor.ipError {
            Button {
                monitor.detectPublicIP()
            } label: {
                Text(verbatim: error)
                    .font(LG.Typography.captionRegular)
                    .foregroundStyle(LG.Accent.readableCoral(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .buttonStyle(.plain)
            .help("Click to Detect")
        } else {
            Button {
                monitor.detectPublicIP()
            } label: {
                Text("Click to Detect")
                    .font(LG.Typography.caption)
                    .foregroundStyle(LG.Accent.readableBlue(for: colorScheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
            }
            .buttonStyle(.plain)
        }
    }
}
