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
    @Binding var isProxyMenuPresented: Bool
    var onPush: (MenuSubRoute) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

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
                    proxyMenu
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

                primaryEgressSection(resolved)
            }
        }
    }

    private var proxyMenu: some View {
        Button {
            isProxyMenuPresented.toggle()
        } label: {
            LGPillMenuLabel(title: Text(proxyModeLabel), statusColor: proxyModeDotColor)
        }
        .buttonStyle(LGGlassPillButtonStyle())
        .fixedSize()
        .popover(isPresented: $isProxyMenuPresented, arrowEdge: .bottom) {
            VStack(spacing: 0) {
                proxyOption("TUN Mode", selected: core.isTunEnabled) {
                    core.setTunEnabled(!core.isTunEnabled)
                }
                proxyOption("System Proxy", selected: core.isSystemProxyEnabled) {
                    core.setSystemProxyEnabled(!core.isSystemProxyEnabled)
                }
                proxyOption("Off", icon: "power") {
                    core.disableProxies()
                }
                .disabled(!core.isTunEnabled && !core.isSystemProxyEnabled)
            }
            .frame(width: 116)
            .padding(LG.Space.xs)
        }
    }

    private func proxyOption(
        _ title: LocalizedStringKey,
        icon: String? = nil,
        selected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            isProxyMenuPresented = false
            action()
        } label: {
            HStack(spacing: LG.Space.xs) {
                Image(systemName: icon ?? "checkmark")
                    .font(LG.Typography.bodySemibold)
                    .frame(width: 18)
                    .opacity(selected || icon != nil ? 1 : 0)
                    .accessibilityHidden(true)
                Text(title)
                    .font(LG.Typography.bodyRegular)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .buttonStyle(LGCardRowButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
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
