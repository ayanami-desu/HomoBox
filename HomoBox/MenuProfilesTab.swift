//
//  MenuProfilesTab.swift
//  HomoBox
//
//  Tab 3 配置页（当前配置、配置列表、提供者/规则集入口与导入操作）与二级页 ProxyProvidersSubView / RuleProvidersSubView
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MenuProfilesTab: View {
    var monitor: CoreMonitor
    var profileStore: ProfileStore
    var coordinator: MenuPanelCoordinator
    var onPush: (MenuSubRoute) -> Void

    @State private var rememberedIntervals: [String: Int] = [:]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: LG.Space.sm) {
                currentProfileCard
                if profileStore.profiles.count > 1 || profileStore.selected == nil {
                    profileListCard
                }
                profileTools
            }
            .padding(LG.Space.sm)
        }
        .scrollIndicators(.never)
        .lgScrollEdgeFade(top: 6, bottom: 10)
    }

    // MARK: - 1. 当前配置卡

    private var currentProfileCard: some View {
        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.smMd, accentTint: LG.Accent.blue) {
            if let selected = profileStore.selected {
                let isUpdating = profileStore.updatingNames.contains(selected.name)
                VStack(alignment: .leading, spacing: LG.Space.sm) {
                    HStack(alignment: .top, spacing: LG.Space.sm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Current Profile")
                                .font(LG.Typography.caption)
                                .foregroundStyle(.secondary)

                            Text(verbatim: selected.displayName)
                                .font(LG.Typography.titleHero)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)

                            Text(currentProfileSubtitle(selected))
                                .font(LG.Typography.captionRegular)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }

                        Spacer(minLength: LG.Space.xs)

                        if let subscription = selected.subscription, !selected.isDeleted {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Auto Update")
                                    .font(LG.Typography.micro)
                                    .foregroundStyle(.secondary)

                                Toggle(
                                    "Auto Update",
                                    isOn: Binding(
                                        get: { subscription.interval != nil },
                                        set: { enabled in
                                            if enabled {
                                                let interval = rememberedIntervals[selected.name] ?? 24
                                                profileStore.setInterval(interval, of: selected)
                                            } else {
                                                if let current = subscription.interval {
                                                    rememberedIntervals[selected.name] = current
                                                }
                                                profileStore.setInterval(nil, of: selected)
                                            }
                                        }
                                    )
                                )
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                            }
                        }
                    }

                    LGHairlineDivider()
                    HStack(spacing: LG.Space.sm) {
                        Button {
                            Task { await Self.updateProfile(selected, in: profileStore) }
                        } label: {
                            HStack(spacing: LG.Space.xs) {
                                if isUpdating {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(LG.Typography.caption)
                                }
                                Text(isUpdating ? "Updating Profile…" : "Update Profile")
                                    .font(LG.Typography.bodySmMedium)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .allowsTightening(true)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LGCardRowButtonStyle())
                        .disabled(selected.subscription == nil || selected.isDeleted || isUpdating)

                        Button {
                            coordinator.openProfileManagement(selecting: selected.name, editContent: true)
                            coordinator.closePanel()
                        } label: {
                            HStack(spacing: LG.Space.xs) {
                                Image(systemName: "square.and.pencil")
                                    .font(LG.Typography.caption)
                                Text("Edit YAML")
                                    .font(LG.Typography.bodySmMedium)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .allowsTightening(true)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LGCardRowButtonStyle())
                        .disabled(selected.isDeleted)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Current Profile")
                        .font(LG.Typography.caption)
                        .foregroundStyle(.secondary)

                    Text("No Profile Selected")
                        .font(LG.Typography.bodySemibold)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func currentProfileSubtitle(_ profile: Profile) -> String {
        if let subscription = profile.subscription {
            let source = profileRowSubtitle(profile)
            if let interval = subscription.interval {
                return "\(source) · \(Subscription.intervalTitle(of: interval))"
            }
            return source
        }
        return ProfileSource.local.title
    }

    // MARK: - 2. 配置列表卡

    private var profileListCard: some View {
        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm) {
            VStack(alignment: .leading, spacing: LG.Space.sm) {
                Text("Profile List")
                    .font(LG.Typography.bodySmSemibold)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, LG.Space.xs)

                if profileStore.profiles.isEmpty {
                    Text("No Profiles")
                        .font(LG.Typography.bodySm)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, LG.Space.sm)
                } else {
                    LGHairlineDivider(inset: 0)

                    VStack(spacing: 2) {
                        ForEach(Array(profileStore.profiles.enumerated()), id: \.element.id) { index, profile in
                            if index > 0 {
                                LGHairlineDivider(inset: LG.Space.smMd)
                            }
                            profileRow(profile)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func profileRow(_ profile: Profile) -> some View {
        let isSelected = profileStore.selectedName == profile.name
        let isUpdating = profileStore.updatingNames.contains(profile.name)
        let rowRadius = LG.Radius.concentric(outer: LG.Radius.lg, inset: LG.Space.sm)

        HStack(spacing: LG.Space.xs) {
            Button {
                profileStore.selectedName = profile.name
            } label: {
                HStack(spacing: LG.Space.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: profile.displayName)
                            .font(isSelected ? LG.Typography.bodySmSemibold : LG.Typography.bodySm)
                            .foregroundStyle(profile.isDeleted ? .secondary : .primary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Text(verbatim: profileRowSubtitle(profile))
                            .font(LG.Typography.captionRegular)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: LG.Space.xs)

                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(LG.Typography.caption)
                            .foregroundStyle(LG.Accent.blue)
                    }
                }
            }
            .buttonStyle(
                LGCardRowButtonStyle(
                    cornerRadius: rowRadius,
                    horizontalPadding: LG.Space.sm,
                    verticalPadding: LG.Space.xs,
                    accentColor: LG.Accent.blue
                )
            )
            .disabled(profile.isDeleted)

            if !isSelected, profile.subscription != nil, !profile.isDeleted {
                Button {
                    Task { await Self.updateProfile(profile, in: profileStore) }
                } label: {
                    Group {
                        if isUpdating {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(LG.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: LG.ControlHeight.sm, height: LG.ControlHeight.sm)
                }
                .buttonStyle(
                    LGCardRowButtonStyle(
                        cornerRadius: rowRadius,
                        horizontalPadding: 0,
                        verticalPadding: 0,
                        expandsWidth: false
                    )
                )
                .disabled(isUpdating)
                .help("Update Profile")
            }
        }
    }

    private func profileRowSubtitle(_ profile: Profile) -> String {
        if let subscription = profile.subscription {
            let host = subscription.url.host(percentEncoded: false) ?? ProfileSource.subscription.title
            let updated = subscription.updatedAt.formatted(.relative(presentation: .named))
            return "\(host) · \(updated)"
        }
        return ProfileSource.local.title
    }

    // MARK: - 配置工具

    private var profileTools: some View {
        VStack(alignment: .leading, spacing: LG.Space.sm) {
            LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.xs) {
                VStack(spacing: 0) {
                    toolRow("Update Providers", icon: "server.rack", detail: "\(monitor.proxyProviders.count) providers") {
                        onPush(.proxyProviders)
                    }
                    LGHairlineDivider(inset: LG.Space.smMd)
                    toolRow("Update Rule Sets", icon: "list.bullet.rectangle", detail: "\(monitor.ruleProviders.count) rule sets") {
                        onPush(.ruleProviders)
                    }
                }
            }

            Text("Import Profile")
                .font(LG.Typography.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, LG.Space.xs)

            LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.xs) {
                VStack(spacing: 0) {
                    toolRow("Add Subscription", icon: "plus") {
                        coordinator.openProfileManagement(openAddSheet: true)
                        coordinator.closePanel()
                    }
                    LGHairlineDivider(inset: LG.Space.smMd)
                    toolRow("Import Local File", icon: "doc.badge.plus") {
                        importLocalFile()
                    }
                    LGHairlineDivider(inset: LG.Space.smMd)
                    toolRow("Manage & Overrides…", icon: "slider.horizontal.3") {
                        coordinator.openProfileManagement()
                        coordinator.closePanel()
                    }
                }
            }
        }
    }

    private func toolRow(_ title: LocalizedStringKey, icon: String, detail: LocalizedStringKey? = nil,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: LG.Space.smMd) {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .frame(width: LG.ControlHeight.xs)
                Text(title)
                Spacer()
                if let detail {
                    Text(detail)
                        .font(LG.Typography.bodySmMedium)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Image(systemName: "chevron.right")
                        .font(LG.Typography.micro)
                        .foregroundStyle(.secondary)
                }
            }
            .font(LG.Typography.bodyRegular)
            .frame(height: LG.ControlHeight.md)
        }
        .buttonStyle(LGCardRowButtonStyle(verticalPadding: 0))
    }


    // MARK: - 导入与更新动作

    private func importLocalFile() {
        coordinator.closePanel()
        NSApplication.shared.activate(ignoringOtherApps: true)

        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.yaml]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        guard panel.runModal() == .OK, let fileURL = panel.url else { return }
        let name = fileURL.deletingPathExtension().lastPathComponent
        Task {
            do {
                try await profileStore.importLocal(fileURL: fileURL, name: name)
                profileStore.selectedName = name
                Notifier.post(id: "profile", title: "Profile Imported", body: name)
            } catch {
                Notifier.post(id: "profile", title: "Failed to Import Profile", body: error.localizedDescription)
            }
        }
    }

    private static func updateProfile(_ profile: Profile, in store: ProfileStore) async {
        do {
            try await store.update(profile)
            Notifier.post(id: "profile", title: "Profile Updated", body: profile.name)
        } catch {
            Notifier.post(id: "profile", title: "Failed to Update Profile", body: error.localizedDescription)
        }
    }
}

// MARK: - 二级页：代理提供者列表

struct ProxyProvidersSubView: View {
    var core: CoreManager
    var monitor: CoreMonitor

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: LG.Space.sm) {
                if core.status != .running {
                    emptyCard(
                        systemImage: "server.rack",
                        title: "Core Not Running",
                        subtitle: "Start the core to view and update proxy providers."
                    )
                } else if monitor.isLoadingProviders && monitor.proxyProviders.isEmpty {
                    LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.lg) {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, LG.Space.xl)
                    }
                } else if monitor.proxyProviders.isEmpty {
                    emptyCard(
                        systemImage: "server.rack",
                        title: "No Proxy Providers",
                        subtitle: "No external proxy providers configured in this profile."
                    )
                } else {
                    LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm) {
                        VStack(spacing: 0) {
                            ForEach(Array(monitor.proxyProviders.enumerated()), id: \.element.id) { index, provider in
                                if index > 0 {
                                    LGHairlineDivider(inset: LG.Space.smMd)
                                }
                                proxyProviderRow(provider)
                            }
                        }
                    }
                }
            }
            .padding(LG.Space.sm)
        }
        .scrollIndicators(.never)
        .lgScrollEdgeFade(top: 6, bottom: 10)
    }

    private func proxyProviderRow(_ provider: ProxyProviderInfo) -> some View {
        let isUpdating = monitor.updatingProxyProviders.contains(provider.name)
        let rowRadius = LG.Radius.concentric(outer: LG.Radius.lg, inset: LG.Space.sm)

        return HStack(spacing: LG.Space.sm) {
            VStack(alignment: .leading, spacing: LG.Space.xs) {
                HStack(spacing: LG.Space.xs) {
                    Text(verbatim: provider.name)
                        .font(LG.Typography.bodySemibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(verbatim: provider.vehicleType)
                        .font(LG.Typography.micro)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, LG.Space.sm)
                        .frame(height: LG.ControlHeight.xs)
                        .background(
                            Capsule(style: .continuous)
                                .fill(LG.Surface.statusPill(for: colorScheme, reduceTransparency: reduceTransparency))
                        )
                        .fixedSize()
                }

                HStack(spacing: LG.Space.xs) {
                    Text("\(provider.proxyCount) nodes")

                    if let updatedAt = provider.updatedAt {
                        Text(verbatim: "·")
                        Text(verbatim: updatedAt.formatted(.relative(presentation: .named)))
                    }
                }
                .font(LG.Typography.captionRegular)
                .foregroundStyle(.secondary)
                .monospacedDigit()

                if let sub = provider.subscriptionInfo,
                   let total = sub.total, total > 0 {
                    let used = (sub.upload ?? 0) + (sub.download ?? 0)
                    Text(verbatim: "\(LG.formatBytes(used)) / \(LG.formatBytes(total))")
                        .font(LG.Typography.captionRegular)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            Spacer(minLength: LG.Space.xs)

            Button {
                monitor.updateProxyProvider(provider.name)
            } label: {
                Group {
                    if isUpdating {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(LG.Typography.bodySm)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: LG.ControlHeight.sm, height: LG.ControlHeight.sm)
            }
            .buttonStyle(
                LGCardRowButtonStyle(
                    cornerRadius: rowRadius,
                    horizontalPadding: 0,
                    verticalPadding: 0,
                    expandsWidth: false
                )
            )
            .disabled(isUpdating)
            .help("Update")
        }
        .padding(.horizontal, LG.Space.xs)
        .padding(.vertical, LG.Space.sm)
    }

    private func emptyCard(
        systemImage: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey
    ) -> some View {
        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.lg) {
            VStack(spacing: LG.Space.sm) {
                Image(systemName: systemImage)
                    .font(LG.Typography.titleHero)
                    .foregroundStyle(.secondary)

                Text(title)
                    .font(LG.Typography.bodySemibold)

                Text(subtitle)
                    .font(LG.Typography.bodySm)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, LG.Space.lg)
        }
    }
}

// MARK: - 二级页：规则集列表

struct RuleProvidersSubView: View {
    var core: CoreManager
    var monitor: CoreMonitor

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: LG.Space.sm) {
                if core.status != .running {
                    emptyCard(
                        systemImage: "list.bullet.rectangle",
                        title: "Core Not Running",
                        subtitle: "Start the core to view and update rule providers."
                    )
                } else if monitor.isLoadingProviders && monitor.ruleProviders.isEmpty {
                    LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.lg) {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, LG.Space.xl)
                    }
                } else if monitor.ruleProviders.isEmpty {
                    emptyCard(
                        systemImage: "list.bullet.rectangle",
                        title: "No Rule Providers",
                        subtitle: "No external rule providers configured in this profile."
                    )
                } else {
                    LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm) {
                        VStack(spacing: 0) {
                            ForEach(Array(monitor.ruleProviders.enumerated()), id: \.element.id) { index, provider in
                                if index > 0 {
                                    LGHairlineDivider(inset: LG.Space.smMd)
                                }
                                ruleProviderRow(provider)
                            }
                        }
                    }
                }
            }
            .padding(LG.Space.sm)
        }
        .scrollIndicators(.never)
        .lgScrollEdgeFade(top: 6, bottom: 10)
    }

    private func ruleProviderRow(_ provider: RuleProviderInfo) -> some View {
        let isUpdating = monitor.updatingRuleProviders.contains(provider.name)
        let rowRadius = LG.Radius.concentric(outer: LG.Radius.lg, inset: LG.Space.sm)

        return HStack(spacing: LG.Space.sm) {
            VStack(alignment: .leading, spacing: LG.Space.xs) {
                HStack(spacing: LG.Space.xs) {
                    Text(verbatim: provider.name)
                        .font(LG.Typography.bodySemibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(verbatim: provider.behavior)
                        .font(LG.Typography.micro)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, LG.Space.sm)
                        .frame(height: LG.ControlHeight.xs)
                        .background(
                            Capsule(style: .continuous)
                                .fill(LG.Surface.statusPill(for: colorScheme, reduceTransparency: reduceTransparency))
                        )
                        .fixedSize()
                }

                HStack(spacing: LG.Space.xs) {
                    Text(verbatim: provider.vehicleType)
                    Text(verbatim: "·")
                    Text("\(provider.ruleCount) rules")

                    if let updatedAt = provider.updatedAt {
                        Text(verbatim: "·")
                        Text(verbatim: updatedAt.formatted(.relative(presentation: .named)))
                    }
                }
                .font(LG.Typography.captionRegular)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }

            Spacer(minLength: LG.Space.xs)

            Button {
                monitor.updateRuleProvider(provider.name)
            } label: {
                Group {
                    if isUpdating {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(LG.Typography.bodySm)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: LG.ControlHeight.sm, height: LG.ControlHeight.sm)
            }
            .buttonStyle(
                LGCardRowButtonStyle(
                    cornerRadius: rowRadius,
                    horizontalPadding: 0,
                    verticalPadding: 0,
                    expandsWidth: false
                )
            )
            .disabled(isUpdating)
            .help("Update")
        }
        .padding(.horizontal, LG.Space.xs)
        .padding(.vertical, LG.Space.sm)
    }

    private func emptyCard(
        systemImage: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey
    ) -> some View {
        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.lg) {
            VStack(spacing: LG.Space.sm) {
                Image(systemName: systemImage)
                    .font(LG.Typography.titleHero)
                    .foregroundStyle(.secondary)

                Text(title)
                    .font(LG.Typography.bodySemibold)

                Text(subtitle)
                    .font(LG.Typography.bodySm)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, LG.Space.lg)
        }
    }
}
