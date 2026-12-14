//
//  MenuBarView.swift
//  HomoBox
//
//  菜单栏主壳体：顶栏状态与模式切换、4 个一级 Tab、单页前进/后退导航与常驻底栏
//

import AppKit
import SwiftUI

/// 一级菜单栏页签
enum MenuTab: String, CaseIterable, Identifiable {
    case overview
    case proxyGroups
    case profiles
    case logs

    var id: Self { self }

    var localizedTitle: String {
        switch self {
        case .overview: String(localized: "Overview")
        case .proxyGroups: String(localized: "Proxy Groups")
        case .profiles: String(localized: "Profile")
        case .logs: String(localized: "Logs")
        }
    }

    var orderIndex: Int {
        switch self {
        case .overview: 0
        case .proxyGroups: 1
        case .profiles: 2
        case .logs: 3
        }
    }
}

/// 单页前进/后退二级路由
enum MenuSubRoute: Hashable {
    case groupDetail(String)
    case proxyProviders
    case ruleProviders
    case coreManagement
    case settings
}

private struct MenuContentHeight: PreferenceKey {
    nonisolated static let defaultValue: CGFloat? = nil

    nonisolated static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

/// 测量滚动内容的自然高度，不用窗口高度反向约束内容。
struct MenuPageScrollView<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            content
                .padding(LG.Space.sm)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: MenuContentHeight.self, value: geometry.size.height)
                    }
                }
        }
        .scrollIndicators(.never)
        .lgScrollEdgeFade(top: 6, bottom: 8)
    }
}

private enum MenuPage: Hashable {
    case tab(MenuTab)
    case detail(MenuSubRoute)
}

/// 菜单栏面板唯一根视图，由 MenuPanelController 挂载在宽 400pt、高度随内容自适应最高 600pt 的无边框透明 NSPanel 中
struct MenuBarRootView: View {
    var core: CoreManager
    var monitor: CoreMonitor
    var profileStore: ProfileStore
    var coreVersion: CoreVersionMonitor
    var launchAtLogin: LaunchAtLogin
    var coordinator: MenuPanelCoordinator

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: MenuTab = .overview
    @State private var tabTransitionDirection: Int = 1
    @State private var pushStack: [MenuSubRoute] = []
    @State private var isPushingRoute = true
    @State private var isHeaderHovered = false
    @State private var isProxyMenuPresented = false
    @State private var presentedSplitGroup: String?
    @State private var measuredContent: (page: MenuPage, height: CGFloat)?
    @State private var measuredHeader: (isDetail: Bool, height: CGFloat)?
    @State private var footerHeight: CGFloat = 0

    private var currentSubRoute: MenuSubRoute? {
        pushStack.last
    }

    private var statusColor: Color {
        switch core.status {
        case .running: LG.Accent.emerald
        case .starting: LG.Accent.amber
        case .failed: LG.Accent.coral
        case .stopped: .secondary
        }
    }

    private var statusSubtitle: String {
        if let profile = profileStore.selected {
            return "\(core.status.title) · \(profile.displayName)"
        }
        return core.status.title
    }

    private func selectTab(_ tab: MenuTab) {
        guard tab != activeTab else { return }
        presentedSplitGroup = nil
        tabTransitionDirection = tab.orderIndex >= activeTab.orderIndex ? 1 : -1
        withAnimation(reduceMotion ? nil : LG.Motion.disclosure) {
            activeTab = tab
        }
    }

    private var currentPage: MenuPage {
        currentSubRoute.map(MenuPage.detail) ?? .tab(activeTab)
    }

    private var desiredBodyHeight: CGFloat? {
        switch currentPage {
        case .tab(.logs):
            return 550
        case .detail(.groupDetail):
            return MenuPanelLayout.maxBodyHeight
        default:
            guard let measuredContent, measuredContent.page == currentPage,
                  let measuredHeader, measuredHeader.isDetail == (currentSubRoute != nil),
                  footerHeight > 0 else { return nil }
            return measuredHeader.height + measuredContent.height + footerHeight
        }
    }

    var body: some View {
        LGPanelShell(pointerX: coordinator.pointerX) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    headerArea
                    LGHairlineDivider(inset: 0)
                }
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    measuredHeader = (currentSubRoute != nil, height)
                }
                contentArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 0) {
                    LGHairlineDivider(inset: 0)
                    bottomBar
                }
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    footerHeight = height
                }
            }
        }
        .frame(width: MenuPanelLayout.width)
        .onChange(of: desiredBodyHeight, initial: true) { _, height in
            guard let height else { return }
            coordinator.updateDesiredBodyHeight(height)
        }
        .onAppear {
            registerCoordinatorCallbacks()
            syncLogsActivity()
        }
        .onChange(of: currentPage) { _, page in
            if measuredContent?.page != page { measuredContent = nil }
        }
        .onChange(of: activeTab) {
            syncLogsActivity()
        }
        .onChange(of: pushStack) {
            syncLogsActivity()
        }
        .onChange(of: coordinator.isPanelOpen) {
            syncLogsActivity()
        }
    }

    // MARK: - 顶栏区域（一级页签 vs 二级页返回栏）

    @ViewBuilder
    private var headerArea: some View {
        Group {
            if let route = currentSubRoute {
                subRouteHeader(route)
            } else {
                rootHeader
            }
        }
        .padding(.horizontal, LG.Space.md)
        .padding(.top, LG.Space.smMd)
        .padding(.bottom, LG.Space.sm)
    }

    private var rootHeader: some View {
        VStack(spacing: LG.Space.sm) {
            HStack(spacing: LG.Space.sm) {
                Button {
                    pushRoute(.coreManagement)
                } label: {
                    HStack(spacing: LG.Space.sm) {
                        coreAppBadge
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: LG.Space.xs) {
                                Text(verbatim: "mihomo")
                                    .font(LG.Typography.cta)
                                Image(systemName: "chevron.right")
                                    .font(LG.Typography.caption)
                                    .foregroundStyle(isHeaderHovered ? LG.Accent.readableBlue(for: colorScheme) : Color.secondary)
                            }

                            HStack(spacing: LG.Space.xs) {
                                LGStatusDot(color: statusColor, size: 6)
                                Text(verbatim: statusSubtitle)
                                    .font(LG.Typography.captionRegular)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                    }
                    .padding(.horizontal, LG.Space.xs)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: LG.Radius.sm, style: .continuous)
                            .fill(isHeaderHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHeaderHovered = $0 }
                .help("Core Management")

                Spacer(minLength: LG.Space.xs)

                Menu {
                    Picker("Mode", selection: Binding(get: { core.mode }, set: { core.mode = $0 })) {
                        ForEach(ProxyMode.allCases) { mode in
                            Text(verbatim: mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    LGPillMenuLabel(title: Text(verbatim: core.mode.title))
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(LGGlassPillButtonStyle(usesNativeGlass: true))
                .fixedSize()
            }

            HStack(spacing: 0) {
                ForEach(MenuTab.allCases) { tab in
                    let selected = activeTab == tab
                    Button {
                        selectTab(tab)
                    } label: {
                        Text(verbatim: tab.localizedTitle)
                            .font(selected ? LG.Typography.bodySemibold : LG.Typography.bodyRegular)
                            .transaction { $0.animation = nil }
                            .foregroundStyle(selected ? LG.Accent.readableBlue(for: colorScheme) : Color.secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: LG.ControlHeight.sm)
                            .overlay(alignment: .bottom) {
                                if selected {
                                    Capsule(style: .continuous)
                                        .fill(LG.Accent.readableBlue(for: colorScheme))
                                        .frame(width: LG.ControlHeight.sm, height: 2)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var coreAppBadge: some View {
        let badgeShape = RoundedRectangle(cornerRadius: LG.Radius.xs, style: .continuous)
        return Image(core.isTunEnabled ? .menuBarIconTun : .menuBarIcon)
            .resizable()
            .scaledToFit()
            .frame(width: 16, height: 16)
            .foregroundStyle(core.status == .running ? LG.Accent.readableBlue(for: colorScheme) : Color.primary)
            .frame(width: LG.ControlHeight.sm, height: LG.ControlHeight.sm)
            .background(
                badgeShape.fill(
                    core.status == .running
                        ? LG.Accent.blue.opacity(0.16)
                        : LG.Surface.statusPill(for: colorScheme, reduceTransparency: reduceTransparency)
                )
            )
            .overlay(
                badgeShape.strokeBorder(
                    LG.Border.cardSubtle(for: colorScheme, contrast: colorSchemeContrast),
                    lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
                )
            )
    }

    private func subRouteHeader(_ route: MenuSubRoute) -> some View {
        HStack(spacing: LG.Space.smMd) {
            Button {
                popRoute()
            } label: {
                Image(systemName: "chevron.left")
                    .font(LG.Typography.bodySmSemibold)
            }
            .buttonStyle(
                LGGlassPillButtonStyle(
                    height: LG.ControlHeight.sm,
                    horizontalPadding: 0,
                    usesNativeGlass: true,
                    isCircular: true
                )
            )
            .help("Back")

            subRouteTitleView(route)
                .frame(maxWidth: .infinity, alignment: .leading)

            subRouteTrailingAction(route)
        }
        .frame(height: LG.ControlHeight.sm)
    }

    @ViewBuilder
    private func subRouteTitleView(_ route: MenuSubRoute) -> some View {
        switch route {
        case .groupDetail(let groupName):
            HStack(spacing: LG.Space.xs) {
                Text(verbatim: groupName)
                    .font(LG.Typography.cta)
                    .offset(y: -1)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)

                if let group = core.proxyGroups.first(where: { $0.name == groupName }) {
                    Text(verbatim: group.type)
                        .font(LG.Typography.micro)
                        .offset(y: 0.5)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        case .proxyProviders:
            Text("Proxy Providers")
                .font(LG.Typography.cta)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)
        case .ruleProviders:
            Text("Rule Providers")
                .font(LG.Typography.cta)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)
        case .coreManagement:
            Text("Core Management")
                .font(LG.Typography.cta)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)
        case .settings:
            Text("Settings")
                .font(LG.Typography.cta)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)
        }
    }

    @ViewBuilder
    private func subRouteTrailingAction(_ route: MenuSubRoute) -> some View {
        switch route {
        case .groupDetail(let groupName):
            let isTesting = core.testingGroups.contains(groupName)
            Button {
                core.testAllProxies(in: groupName)
            } label: {
                HStack(spacing: LG.Space.xs) {
                    if isTesting {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "speedometer")
                            .font(LG.Typography.caption)
                    }
                    Text("Test All")
                        .font(LG.Typography.bodySmMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                }
            }
            .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
            .disabled(core.status != .running || isTesting)

        case .proxyProviders:
            let isUpdatingAll = !monitor.updatingProxyProviders.isEmpty
            Button {
                monitor.updateAllProxyProviders()
            } label: {
                HStack(spacing: LG.Space.xs) {
                    if isUpdatingAll {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(LG.Typography.caption)
                    }
                    Text("Update All")
                        .font(LG.Typography.bodySmMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                }
            }
            .buttonStyle(
                LGGlassPillButtonStyle(
                    height: LG.ControlHeight.sm,
                    horizontalPadding: LG.Space.smMd,
                    usesNativeGlass: true
                )
            )
            .disabled(core.status != .running || monitor.proxyProviders.isEmpty || isUpdatingAll)

        case .ruleProviders:
            let isUpdatingAll = !monitor.updatingRuleProviders.isEmpty
            Button {
                monitor.updateAllRuleProviders()
            } label: {
                HStack(spacing: LG.Space.xs) {
                    if isUpdatingAll {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(LG.Typography.caption)
                    }
                    Text("Update All")
                        .font(LG.Typography.bodySmMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                }
            }
            .buttonStyle(
                LGGlassPillButtonStyle(
                    height: LG.ControlHeight.sm,
                    horizontalPadding: LG.Space.smMd,
                    usesNativeGlass: true
                )
            )
            .disabled(core.status != .running || monitor.ruleProviders.isEmpty || isUpdatingAll)

        case .coreManagement, .settings:
            EmptyView()
        }
    }

    // MARK: - 主内容区（支持二级前进/后退与一级 Tab 方向切换）

    private var contentArea: some View {
        let page = currentPage
        return ZStack {
            Group {
                switch page {
                case .detail(let route):
                    subRouteContent(route)
                case .tab(let tab):
                    tabContent(tab)
                }
            }
            .onPreferenceChange(MenuContentHeight.self) { height in
                // 转场期间旧页面仍可能上报高度。
                guard page == currentPage, let height else { return }
                measuredContent = (page, height)
            }
            .id(page)
            .transition(currentSubRoute == nil ? tabTransition : routeTransition)
        }
        .clipped()
    }

    @ViewBuilder
    private func tabContent(_ tab: MenuTab) -> some View {
        switch tab {
        case .overview:
            MenuOverviewTab(
                core: core,
                monitor: monitor,
                isProxyMenuPresented: $isProxyMenuPresented,
                onPush: pushRoute
            )
        case .proxyGroups:
            MenuProxyGroupsTab(
                core: core,
                presentedSplitGroup: $presentedSplitGroup
            )
        case .profiles:
            MenuProfilesTab(
                monitor: monitor,
                profileStore: profileStore,
                coordinator: coordinator,
                onPush: pushRoute
            )
        case .logs:
            MenuLogsTab(
                core: core,
                monitor: monitor,
                coordinator: coordinator
            )
        }
    }

    @ViewBuilder
    private func subRouteContent(_ route: MenuSubRoute) -> some View {
        switch route {
        case .groupDetail(let groupName):
            ProxyGroupDetailView(core: core, groupName: groupName)
        case .proxyProviders:
            ProxyProvidersSubView(core: core, monitor: monitor)
        case .ruleProviders:
            RuleProvidersSubView(core: core, monitor: monitor)
        case .coreManagement:
            CoreManagementSubView(
                core: core,
                profileStore: profileStore,
                coreVersion: coreVersion,
                coordinator: coordinator
            )
        case .settings:
            SettingsSubView(
                core: core,
                launchAtLogin: launchAtLogin,
                coordinator: coordinator
            )
        }
    }

    private var routeTransition: AnyTransition {
        if reduceMotion {
            return .identity
        }
        if isPushingRoute {
            return .asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            )
        } else {
            return .asymmetric(
                insertion: .move(edge: .leading).combined(with: .opacity),
                removal: .move(edge: .trailing).combined(with: .opacity)
            )
        }
    }

    private var tabTransition: AnyTransition {
        if reduceMotion {
            return .identity
        }
        let insertionEdge: Edge = tabTransitionDirection >= 0 ? .trailing : .leading
        let removalEdge: Edge = tabTransitionDirection >= 0 ? .leading : .trailing
        return .asymmetric(
            insertion: .offset(x: insertionEdge == .trailing ? 22 : -22).combined(with: .opacity),
            removal: .offset(x: removalEdge == .leading ? -22 : 22).combined(with: .opacity)
        )
    }

    // MARK: - 常驻底栏

    private var bottomBar: some View {
        let isSettingsActive = currentSubRoute == .settings

        return HStack(spacing: LG.Space.sm) {
            Button {
                core.openPanel()
                coordinator.closePanel()
            } label: {
                HStack(spacing: LG.Space.xs) {
                    if core.isUpdatingPanel {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.up.forward.app")
                            .font(LG.Typography.caption)
                    }
                    Text("Dashboard")
                        .font(LG.Typography.bodySmMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                }
            }
            .disabled(core.status != .running || core.isUpdatingPanel)
            .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))

            Spacer(minLength: LG.Space.xs)

            Button {
                if isSettingsActive {
                    popRoute()
                } else {
                    pushRoute(.settings)
                }
            } label: {
                HStack(spacing: LG.Space.xs) {
                    Image(systemName: "gearshape")
                        .font(LG.Typography.caption)
                    Text("Settings")
                        .font(LG.Typography.bodySmMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                }
            }
            .buttonStyle(LGCardRowButtonStyle(isSelected: isSettingsActive, expandsWidth: false))

            Button {
                coordinator.closePanel()
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(LG.Typography.bodySmSemibold)
                    .foregroundStyle(LG.Accent.readableCoral(for: colorScheme))
            }
            .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
            .help("Quit HomoBox")
        }
        .padding(.horizontal, LG.Space.md)
        .padding(.vertical, LG.Space.sm)
    }

    // MARK: - 导航辅助

    private func pushRoute(_ route: MenuSubRoute) {
        guard pushStack.last != route else { return }
        if route == .settings {
            launchAtLogin.refresh()
        }
        isPushingRoute = true
        withAnimation(reduceMotion ? nil : LG.Motion.stageTransition) {
            pushStack.append(route)
        }
    }

    private func popRoute() {
        guard !pushStack.isEmpty else { return }
        isPushingRoute = false
        withAnimation(reduceMotion ? nil : LG.Motion.stageTransition) {
            _ = pushStack.popLast()
        }
    }

    private func registerCoordinatorCallbacks() {
        coordinator.onEscape = {
            if presentedSplitGroup != nil {
                presentedSplitGroup = nil
                return true
            }
            if isProxyMenuPresented {
                isProxyMenuPresented = false
                return true
            }
            if !pushStack.isEmpty {
                popRoute()
                return true
            }
            return false
        }
        coordinator.onPanelClose = {
            isProxyMenuPresented = false
            presentedSplitGroup = nil
        }
    }

    private func syncLogsActivity() {
        let isLogsActive = coordinator.isPanelOpen && pushStack.isEmpty && activeTab == .logs
        monitor.setLogsTabActive(isLogsActive)
    }
}
