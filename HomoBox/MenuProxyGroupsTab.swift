//
//  MenuProxyGroupsTab.swift
//  HomoBox
//
//  Tab 2 策略组页（主策略组全量展开 + 分流策略组双列网格）与二级页 ProxyGroupDetailView
//

import SwiftUI

struct MenuProxyGroupsTab: View {
    var core: CoreManager
    var onPush: (MenuSubRoute) -> Void

    private var primaryGroup: ProxyGroup? {
        core.proxyGroups.first
    }

    private var splitGroups: [ProxyGroup] {
        Array(core.proxyGroups.dropFirst())
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: LG.Space.sm) {
                if let primary = primaryGroup {
                    primaryGroupCard(primary)

                    if !splitGroups.isEmpty {
                        splitGroupsSection(splitGroups)
                    }
                } else {
                    emptyCard
                }
            }
            .padding(LG.Space.sm)
        }
        .scrollIndicators(.never)
        .lgScrollEdgeFade(top: 6, bottom: 10)
    }

    private func primaryGroupCard(_ group: ProxyGroup) -> some View {
        let isTestingAll = core.testingGroups.contains(group.name)

        return LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm, accentTint: LG.Accent.blue) {
            VStack(alignment: .leading, spacing: LG.Space.sm) {
                HStack(spacing: LG.Space.xs) {
                    Text(verbatim: group.name)
                        .font(LG.Typography.titleSm)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(verbatim: group.type)
                        .font(LG.Typography.micro)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()

                    Spacer(minLength: LG.Space.xs)

                    Button {
                        core.testAllProxies(in: group.name)
                    } label: {
                        HStack(spacing: LG.Space.xs) {
                            if isTestingAll {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "speedometer")
                                    .font(LG.Typography.micro)
                            }
                            Text("Test All")
                                .font(LG.Typography.caption)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .allowsTightening(true)
                        }
                    }
                    .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
                    .disabled(core.status != .running || isTestingAll)
                }
                .padding(.horizontal, LG.Space.xs)

                LGHairlineDivider(inset: 0)

                VStack(spacing: 2) {
                    ForEach(Array(group.members.enumerated()), id: \.element.id) { index, member in
                        if index > 0 {
                            LGHairlineDivider(inset: LG.Space.smMd)
                        }
                        ProxyMemberRow(core: core, group: group, member: member, isDetail: false)
                    }
                }
            }
        }
    }

    private func splitGroupsSection(_ groups: [ProxyGroup]) -> some View {
        VStack(alignment: .leading, spacing: LG.Space.xs) {
            Text("Split Groups")
                .font(LG.Typography.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, LG.Space.xs)

            LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.xs) {
                LazyVStack(spacing: 0) {
                    ForEach(groups) { group in
                        if group.id != groups.first?.id {
                            LGHairlineDivider(inset: LG.Space.smMd)
                        }
                        SplitGroupRow(
                            group: group,
                            isTesting: core.testingGroups.contains(group.name),
                            isTestDisabled: core.status != .running,
                            onOpen: { onPush(.groupDetail(group.name)) },
                            onTest: { core.testAllProxies(in: group.name) }
                        )
                    }
                }
            }
        }
    }

    private var emptyCard: some View {
        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.lg) {
            VStack(spacing: LG.Space.sm) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(LG.Typography.titleHero)
                    .foregroundStyle(.secondary)

                Text("No Proxy Groups")
                    .font(LG.Typography.bodySemibold)

                Text(core.status == .running
                    ? "No selectable proxy groups in the active profile."
                    : "Start the core with a profile to manage proxy groups."
                )
                .font(LG.Typography.bodySm)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, LG.Space.lg)
        }
    }
}

// MARK: - 二级页：策略组详情

struct ProxyGroupDetailView: View {
    var core: CoreManager
    let groupName: String

    @State private var searchText = ""

    private var group: ProxyGroup? {
        core.proxyGroups.first { $0.name == groupName }
    }

    private func filteredMembers(in group: ProxyGroup) -> [ProxyGroup.Member] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return group.members }
        return group.members.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: LG.Space.sm) {
            HStack(spacing: LG.Space.sm) {
                LGSearchField(
                    "Search nodes…",
                    text: $searchText,
                    height: LG.ControlHeight.sm,
                    cornerRadius: LG.Radius.sm
                )
                if let group {
                    Text("\(group.members.count) nodes")
                        .font(LG.Typography.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .fixedSize()
                }
            }
            .padding(.horizontal, LG.Space.sm)
            .padding(.top, LG.Space.sm)

            ScrollView(showsIndicators: false) {
                if let group {
                    let members = filteredMembers(in: group)
                    if members.isEmpty {
                        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.lg) {
                            Text("No Matching Nodes")
                                .font(LG.Typography.bodySm)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, LG.Space.md)
                        }
                    } else {
                        LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.sm) {
                            LazyVStack(spacing: 0) {
                                ForEach(members) { member in
                                    if member.id != members.first?.id {
                                        LGHairlineDivider(inset: LG.Space.smMd)
                                    }
                                    ProxyMemberRow(core: core, group: group, member: member)
                                }
                            }
                        }
                    }
                } else {
                    LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.lg) {
                        Text("Group Unavailable")
                            .font(LG.Typography.bodySm)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, LG.Space.md)
                    }
                }
            }
            .contentMargins(.horizontal, LG.Space.sm, for: .scrollContent)
            .contentMargins(.bottom, LG.Space.sm, for: .scrollContent)
            .scrollIndicators(.never)
            .lgScrollEdgeFade(top: 6, bottom: 10)
        }
    }
}

// MARK: - 分流策略组行

private struct SplitGroupRow: View {
    let group: ProxyGroup
    let isTesting: Bool
    let isTestDisabled: Bool
    let onOpen: () -> Void
    let onTest: () -> Void

    var body: some View {
        HStack(spacing: LG.Space.xs) {
            Button(action: onOpen) {
                HStack(spacing: LG.Space.sm) {
                    VStack(alignment: .leading, spacing: LG.Space.xs) {
                        Text(verbatim: group.name)
                            .font(LG.Typography.bodySemibold)
                        Text(verbatim: group.now ?? "—")
                            .font(LG.Typography.captionRegular)
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .truncationMode(.middle)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(LG.Typography.micro)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(LGCardRowButtonStyle())

            Button(action: onTest) {
                HStack(spacing: LG.Space.xs) {
                    if isTesting {
                        ProgressView().controlSize(.mini)
                    } else {
                        if let member = group.selectedMember, let delay = member.delayText {
                            Text(verbatim: delay)
                                .monospacedDigit()
                                .foregroundStyle(LG.delayColor(for: member.delay))
                        }
                        Image(systemName: "speedometer").foregroundStyle(.secondary)
                    }
                }
                .font(LG.Typography.caption)
                .fixedSize()
                .frame(minWidth: LG.ControlHeight.xs, minHeight: LG.ControlHeight.sm)
            }
            .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
            .disabled(isTestDisabled || isTesting)
            .help("Test All")
        }
    }
}

// MARK: - 共享节点行

private struct ProxyMemberRow: View {
    var core: CoreManager
    var group: ProxyGroup
    var member: ProxyGroup.Member

    var isDetail = true

    private var isSelected: Bool {
        group.now == member.name
    }

    private var isTesting: Bool {
        core.testingProxies.contains(member.name)
    }

    var body: some View {
        let rowRadius = LG.Radius.concentric(outer: LG.Radius.lg, inset: LG.Space.sm)

        HStack(spacing: LG.Space.xs) {
            Button {
                core.selectProxy(member.name, in: group.name)
            } label: {
                VStack(alignment: .leading, spacing: LG.Space.xs) {
                    HStack(spacing: LG.Space.sm) {
                        if isSelected || !isDetail {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(LG.Typography.bodySm)
                                .foregroundStyle(isSelected ? LG.Accent.blue : .secondary.opacity(0.45))
                        }

                        Text(verbatim: member.name)
                            .font(isDetail
                                  ? (isSelected ? LG.Typography.bodySemibold : LG.Typography.bodyRegular)
                                  : (isSelected ? LG.Typography.bodySmSemibold : LG.Typography.bodySm))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer(minLength: LG.Space.xs)

                        if let delayText = member.delayText {
                            Text(verbatim: delayText)
                                .font(LG.Typography.caption)
                                .foregroundStyle(LG.delayColor(for: member.delay))
                                .monospacedDigit()
                                .fixedSize()
                        }
                    }

                    if isSelected, let delay = member.delay, delay > 0, isDetail {
                        LGLatencyBar(delay: delay, height: 3)
                    }
                }
            }
            .buttonStyle(
                LGCardRowButtonStyle(
                    isSelected: isDetail && isSelected,
                    cornerRadius: rowRadius,
                    horizontalPadding: LG.Space.sm,
                    verticalPadding: isDetail ? LG.Space.smMd : LG.Space.xs,
                    accentColor: LG.Accent.blue
                )
            )
            .disabled(!group.isSelectable)
            .help(member.name)

            Button {
                core.testProxyDelay(member.name, in: group.name)
            } label: {
                Group {
                    if isTesting {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "speedometer")
                            .font(LG.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: isDetail ? LG.ControlHeight.sm : LG.ControlHeight.xs,
                       height: isDetail ? LG.ControlHeight.sm : LG.ControlHeight.xs)
            }
            .buttonStyle(
                LGCardRowButtonStyle(
                    cornerRadius: rowRadius,
                    horizontalPadding: 0,
                    verticalPadding: 0,
                    expandsWidth: false
                )
            )
            .disabled(core.status != .running || isTesting)
            .help("Test Latency")
        }
    }
}
