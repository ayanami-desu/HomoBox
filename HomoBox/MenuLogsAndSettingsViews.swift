//
//  MenuLogsAndSettingsViews.swift
//  HomoBox
//
//  Tab 4 实时日志页（MenuLogsTab）与二级页（CoreManagementSubView、SettingsSubView）
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Tab 4：实时日志

struct MenuLogsTab: View {
    var core: CoreManager
    var monitor: CoreMonitor
    var coordinator: MenuPanelCoordinator

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var searchText = ""
    @State private var hoveredLevel: LogLevelFilter?

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private static let exportDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    private var filteredEntries: [LogEntry] {
        let minRank = monitor.logStreamLevel.severityRank
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return monitor.logEntries.filter { entry in
            guard entry.level.severityRank >= minRank else { return false }
            guard !query.isEmpty else { return true }
            return entry.payload.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: LG.Space.sm) {
            logControls
            logStreamCard
        }
        .padding(LG.Space.sm)
    }

    private var logControls: some View {
        VStack(spacing: LG.Space.sm) {
            HStack(spacing: LG.Space.xs) {
                ForEach(LogLevelFilter.allCases) { level in
                    levelPill(level)
                }
                Spacer(minLength: 0)
                Button("Core Log", systemImage: "arrow.up.forward.square") {
                    coordinator.openAppWindow(id: CoreLogView.windowID)
                    coordinator.closePanel()
                }
                .font(LG.Typography.caption)
                .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
                .help("Open Log Window")
            }

            HStack(spacing: LG.Space.xs) {
                LGSearchField("Search logs…", text: $searchText, height: LG.ControlHeight.sm, cornerRadius: LG.Radius.sm)
                Button("Clear", systemImage: "trash") { monitor.clearLogs() }
                    .help("Clear Logs")
                    .disabled(monitor.logEntries.isEmpty)
                Button("Export", systemImage: "square.and.arrow.up") { exportLogs() }
                    .help("Export Logs")
                    .disabled(monitor.logEntries.isEmpty)
            }
            .font(LG.Typography.bodySmMedium)
            .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
        }
        .padding(.horizontal, LG.Space.xs)
    }

    private func levelPill(_ level: LogLevelFilter) -> some View {
        let isSelected = monitor.logStreamLevel == level
        let isHovered = hoveredLevel == level
        let selectedFill = selectedPillFill(for: level)
        let selectedText = selectedPillTextColor(for: level)
        let pillShape = Capsule(style: .continuous)

        return Button {
            withAnimation(reduceMotion ? nil : LG.Motion.hover) {
                monitor.logStreamLevel = level
            }
        } label: {
            Text(verbatim: level.badgeTitle)
                .font(LG.Typography.micro)
                .foregroundStyle(isSelected ? selectedText : (isHovered ? Color.primary : Color.secondary))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)
                .padding(.horizontal, LG.Space.sm)
                .frame(height: LG.ControlHeight.xs)
                .background {
                    if isSelected {
                        pillShape.fill(selectedFill)
                    } else if isHovered {
                        pillShape.fill(LG.Surface.statusPill(for: colorScheme, reduceTransparency: reduceTransparency))
                    }
                }
                .overlay {
                    if isSelected && isHovered {
                        pillShape.strokeBorder(selectedText.opacity(0.65), lineWidth: 1)
                    } else if (isSelected || isHovered) && colorSchemeContrast == .increased {
                        pillShape.strokeBorder(LG.Border.highContrastStroke(for: colorScheme), lineWidth: 0.75)
                    }
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .contentShape(pillShape)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { inside in
            if inside {
                hoveredLevel = level
            } else if isHovered {
                hoveredLevel = nil
            }
        }
        .animation(reduceMotion ? nil : LG.Motion.hover, value: isHovered)
        .animation(reduceMotion ? nil : LG.Motion.hover, value: isSelected)
    }

    private func selectedPillFill(for level: LogLevelFilter) -> Color {
        switch level {
        case .debug:
            colorScheme == .dark ? LG.Accent.cyan : LG.Accent.readableCyan(for: .light)
        case .info:
            LG.Accent.readableBlue(for: colorScheme)
        case .warning:
            colorScheme == .dark ? LG.Accent.amber : LG.Accent.readableAmber(for: .light)
        case .error:
            LG.Accent.readableCoral(for: colorScheme)
        case .silent:
            colorScheme == .dark
                ? Color.white.opacity(reduceTransparency ? 0.94 : 0.88)
                : Color(white: 0.22)
        }
    }

    private func selectedPillTextColor(for level: LogLevelFilter) -> Color {
        switch level {
        case .debug where colorScheme == .dark,
             .warning where colorScheme == .dark,
             .silent where colorScheme == .dark:
            LG.Accent.onLightAccentInk
        default:
            Color.white
        }
    }

    private var logStreamCard: some View {
        let entries = filteredEntries
        return LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm) {
            Group {
                if monitor.logStreamLevel == .silent {
                    VStack(spacing: LG.Space.xs) {
                        Image(systemName: "speaker.slash")
                            .font(LG.Typography.titleSm)
                            .foregroundStyle(.secondary)
                        Text("Log Stream Silenced")
                            .font(LG.Typography.bodySmSemibold)
                        Text("Switch to another level to resume live logs.")
                            .font(LG.Typography.captionRegular)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if core.status != .running && entries.isEmpty {
                    VStack(spacing: LG.Space.xs) {
                        Image(systemName: "terminal")
                            .font(LG.Typography.titleSm)
                            .foregroundStyle(.secondary)
                        Text("Core Not Running")
                            .font(LG.Typography.bodySmSemibold)
                        Text("Start the core to stream live logs.")
                            .font(LG.Typography.captionRegular)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if entries.isEmpty {
                    VStack(spacing: LG.Space.xs) {
                        Image(systemName: "text.alignleft")
                            .font(LG.Typography.titleSm)
                            .foregroundStyle(.secondary)
                        Text("No Logs")
                            .font(LG.Typography.bodySmMedium)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            LazyVStack(alignment: .leading, spacing: LG.Space.xs) {
                                ForEach(entries) { entry in
                                    logLine(entry)
                                        .id(entry.id)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .scrollIndicators(.never)
                        .lgScrollEdgeFade(top: 6, bottom: 10)
                        .onChange(of: entries.last?.id) { _, lastID in
                            guard let lastID else { return }
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func logLine(_ entry: LogEntry) -> some View {
        let levelColor = readableColor(for: entry.level)
        let timeText = Self.timeFormatter.string(from: entry.timestamp)

        let badgeText = Text(verbatim: "[\(entry.level.badgeTitle)] ").foregroundStyle(levelColor)
        let timestampText = Text(verbatim: "[\(timeText)] ").foregroundStyle(.secondary)
        let payloadText = Text(verbatim: entry.payload).foregroundStyle(.primary)

        return Text("\(badgeText)\(timestampText)\(payloadText)")
            .font(LG.Typography.mono)
            .monospacedDigit()
            .lineSpacing(2)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func readableColor(for level: LogLevelFilter) -> Color {
        switch level {
        case .debug: LG.Accent.readableCyan(for: colorScheme)
        case .info: LG.Accent.readableBlue(for: colorScheme)
        case .warning: LG.Accent.readableAmber(for: colorScheme)
        case .error: LG.Accent.readableCoral(for: colorScheme)
        case .silent: Color.secondary
        }
    }

    private func exportLogs() {
        let content = monitor.exportLogsText()
        coordinator.closePanel()
        NSApplication.shared.activate(ignoringOtherApps: true)

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.log, .plainText]
        panel.nameFieldStringValue = "mihomo-\(Self.exportDateFormatter.string(from: .now)).log"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            Notifier.post(id: "log-export", title: "Failed to Export Logs", body: error.localizedDescription)
        }
    }
}

// MARK: - 二级页：内核管理

struct CoreManagementSubView: View {
    var core: CoreManager
    var profileStore: ProfileStore
    var coreVersion: CoreVersionMonitor
    var coordinator: MenuPanelCoordinator

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var statusColor: Color {
        switch core.status {
        case .running: LG.Accent.emerald
        case .starting: LG.Accent.amber
        case .failed: LG.Accent.coral
        case .stopped: .secondary
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: LG.Space.sm) {
                statusCard
                actionsCard
            }
            .padding(LG.Space.sm)
        }
        .scrollIndicators(.never)
        .lgScrollEdgeFade(top: 6, bottom: 10)
    }

    private var statusCard: some View {
        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.smMd, accentTint: statusColor) {
            HStack(spacing: LG.Space.md) {
                Image(core.isTunEnabled ? .menuBarIconTun : .menuBarIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .foregroundStyle(core.status == .running ? LG.Accent.readableBlue(for: colorScheme) : Color.primary)
                    .frame(width: LG.ControlHeight.lg, height: LG.ControlHeight.lg)
                    .background(
                        Circle()
                            .fill(LG.Surface.statusPill(for: colorScheme, reduceTransparency: reduceTransparency))
                    )

                VStack(alignment: .leading, spacing: LG.Space.xs) {
                    HStack(spacing: LG.Space.xs) {
                        Text(verbatim: "mihomo")
                            .font(LG.Typography.cta)
                        Text(verbatim: coreVersion.version ?? "—")
                            .font(LG.Typography.bodySmMedium)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    HStack(spacing: LG.Space.xs) {
                        LGStatusDot(color: statusColor, size: 6)
                        Text(verbatim: core.status.title)
                            .font(LG.Typography.bodySm)
                            .foregroundStyle(.secondary)

                        if let profile = profileStore.selected {
                            Text(verbatim: "· \(profile.displayName)")
                                .font(LG.Typography.bodySm)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }

                    if core.status == .running, let startedAt = core.startedAt {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(verbatim: LG.formatDuration(max(0, context.date.timeIntervalSince(startedAt))))
                                .font(LG.Typography.captionRegular)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var actionsCard: some View {
        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm) {
            VStack(spacing: 0) {
                actionRow(
                    title: core.isUpdatingCore ? "Updating Core…" : "Update Core",
                    systemImage: "arrow.down.circle",
                    isLoading: core.isUpdatingCore
                ) {
                    core.updateCore(currentVersion: coreVersion.version)
                }
                .disabled(core.isUpdatingCore)

                LGHairlineDivider(inset: LG.Space.smMd)

                actionRow(
                    title: "Restart Core",
                    systemImage: "arrow.clockwise"
                ) {
                    core.restart()
                }
                .disabled(profileStore.selected == nil || core.isUpdatingCore)

                LGHairlineDivider(inset: LG.Space.smMd)

                actionRow(
                    title: "Open Core Folder",
                    systemImage: "folder"
                ) {
                    CoreDirectory.open()
                    coordinator.closePanel()
                }
            }
        }
    }

    private func actionRow(
        title: LocalizedStringKey,
        systemImage: String,
        isLoading: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let rowRadius = LG.Radius.concentric(outer: LG.Radius.lg, inset: LG.Space.sm)

        return Button(action: action) {
            HStack(spacing: LG.Space.smMd) {
                Group {
                    if isLoading {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: systemImage)
                            .font(LG.Typography.bodyRegular)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 18)

                Text(title)
                    .font(LG.Typography.bodyRegular)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)

                Spacer()
            }
        }
        .buttonStyle(
            LGCardRowButtonStyle(
                cornerRadius: rowRadius,
                horizontalPadding: LG.Space.sm,
                verticalPadding: LG.Space.sm
            )
        )
    }
}

// MARK: - 二级页：设置与关于

private struct AppearancePicker: View {
    @AppStorage(AppAppearance.key) private var appearance: AppAppearance = .system

    var body: some View {
        Picker("Appearance", selection: $appearance) {
            Text("Follow System").tag(AppAppearance.system)
            Text("Light").tag(AppAppearance.light)
            Text("Dark").tag(AppAppearance.dark)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .onChange(of: appearance) { _, value in
            value.apply()
        }
    }
}

struct SettingsSubView: View {
    var core: CoreManager
    var launchAtLogin: LaunchAtLogin
    var coordinator: MenuPanelCoordinator

    @Environment(\.colorScheme) private var colorScheme

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: LG.Space.smMd) {
                sectionGroup(title: "Appearance") {
                    AppearancePicker()
                }

                sectionGroup(title: "System") {
                    toggleRow(
                        title: "Launch at Login",
                        systemImage: "power.circle",
                        isOn: Binding(
                            get: { launchAtLogin.isEnabled },
                            set: { launchAtLogin.setEnabled($0) }
                        )
                    )

                    LGHairlineDivider(inset: LG.Space.smMd)

                    actionRow(
                        title: core.isUpdatingPanel ? "Downloading Dashboard…" : "Update Dashboard",
                        systemImage: "arrow.down.circle",
                        isLoading: core.isUpdatingPanel
                    ) {
                        core.updatePanel()
                    }
                    .disabled(core.status != .running || core.isUpdatingPanel)
                }

                sectionGroup(title: "About") {
                    HStack(spacing: LG.Space.smMd) {
                        Image(systemName: "info.circle")
                            .font(LG.Typography.bodyRegular)
                            .foregroundStyle(.secondary)
                            .frame(width: 18)

                        Text("App Version")
                            .font(LG.Typography.bodyRegular)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .allowsTightening(true)

                        Spacer()

                        Text(verbatim: appVersion)
                            .font(LG.Typography.bodySmMedium)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, LG.Space.sm)
                    .padding(.vertical, LG.Space.sm)
                }

                LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm) {
                    VStack(spacing: 0) {
                        actionRow(
                            title: "Restart HomoBox",
                            systemImage: "arrow.clockwise"
                        ) {
                            coordinator.closePanel()
                            AppDelegate.relaunch(stopping: core)
                        }

                        LGHairlineDivider(inset: LG.Space.smMd)

                        actionRow(
                            title: "Quit HomoBox",
                            systemImage: "rectangle.portrait.and.arrow.right",
                            trailingText: "⌘Q",
                            tint: LG.Accent.readableCoral(for: colorScheme)
                        ) {
                            coordinator.closePanel()
                            NSApplication.shared.terminate(nil)
                        }
                    }
                }
            }
            .padding(LG.Space.sm)
        }
        .scrollIndicators(.never)
        .lgScrollEdgeFade(top: 6, bottom: 10)
        .onAppear {
            launchAtLogin.refresh()
        }
    }

    private func sectionGroup<Content: View>(
        title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: LG.Space.xs) {
            Text(title)
                .font(LG.Typography.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, LG.Space.xs)

            LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm) {
                VStack(spacing: 0) {
                    content()
                }
            }
        }
    }

    private func toggleRow(
        title: LocalizedStringKey,
        systemImage: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: LG.Space.smMd) {
            Image(systemName: systemImage)
                .font(LG.Typography.bodyRegular)
                .foregroundStyle(.secondary)
                .frame(width: 18)

            Text(title)
                .font(LG.Typography.bodyRegular)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)

            Spacer()

            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, LG.Space.sm)
        .padding(.vertical, LG.Space.sm)
    }

    private func actionRow(
        title: LocalizedStringKey,
        systemImage: String,
        trailingText: String? = nil,
        tint: Color? = nil,
        isLoading: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let rowRadius = LG.Radius.concentric(outer: LG.Radius.lg, inset: LG.Space.sm)

        return Button(action: action) {
            HStack(spacing: LG.Space.smMd) {
                Group {
                    if isLoading {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: systemImage)
                            .font(LG.Typography.bodyRegular)
                            .foregroundStyle(tint ?? .secondary)
                    }
                }
                .frame(width: 18)

                Text(title)
                    .font(LG.Typography.bodyRegular)
                    .foregroundStyle(tint ?? .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)

                Spacer()

                if let trailingText {
                    Text(verbatim: trailingText)
                        .font(LG.Typography.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .buttonStyle(
            LGCardRowButtonStyle(
                cornerRadius: rowRadius,
                horizontalPadding: LG.Space.sm,
                verticalPadding: LG.Space.sm
            )
        )
    }
}
