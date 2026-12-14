//
//  ProfileManagementView.swift
//  HomoBox
//
//  统一管理配置：macOS 26 原生 NavigationSplitView 液态玻璃侧边栏、单层内嵌卡详情与 YAML 编辑器
//

import SwiftUI

struct ProfileManagementView: View {
    static let windowID = "profile-management"

    private enum SidebarItem: Hashable {
        case profile(String)
        case globalOverride
        case runtimeConfig
    }

    private enum ProfileDetailTab: String, CaseIterable, Identifiable {
        case info
        case content
        case override

        var id: Self { self }

        func title(isReadOnly: Bool) -> String {
            switch self {
            case .info: String(localized: "Info")
            case .content: isReadOnly ? String(localized: "View Config") : String(localized: "Edit Config")
            case .override: String(localized: "Override")
            }
        }
    }

    @Environment(CoreManager.self) private var core
    @Environment(ProfileStore.self) private var profileStore
    @Environment(ProfileWindowRequest.self) private var windowRequest
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var selection: SidebarItem?
    @State private var selectedTab: ProfileDetailTab = .info
    @State private var isAddSheetPresented = false
    @State private var pendingPrefillURL: String?
    @State private var profilePendingDelete: Profile?
    @State private var deleteErrorMessage: String?

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 204, ideal: 224, max: 268)
        } detail: {
            detailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 820, minHeight: 560)
        .navigationTitle("Profiles")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Profile", systemImage: "plus") {
                    pendingPrefillURL = nil
                    isAddSheetPresented = true
                }
                .labelStyle(.titleAndIcon)
            }
        }
        .onAppear {
            applyWindowRequest()
            syncInitialSelection()
        }
        .onChange(of: windowRequest.triggerID) {
            applyWindowRequest()
        }
        .sheet(isPresented: $isAddSheetPresented, onDismiss: { pendingPrefillURL = nil }) {
            AddProfileView(initialSubscriptionURL: pendingPrefillURL) { addedName in
                selection = .profile(addedName)
                selectedTab = .info
            }
        }
        .confirmationDialog(
            "Delete “\(profilePendingDelete?.name ?? "")”?",
            isPresented: Binding(
                get: { profilePendingDelete != nil },
                set: { if !$0 { profilePendingDelete = nil } }
            ),
            presenting: profilePendingDelete
        ) { profile in
            Button("Move to Trash", role: .destructive) {
                delete(profile)
            }
        } message: { _ in
            Text("The profile file will be moved to the Trash, and its profile override will be removed.")
        }
        .alert("Unable to Delete Profile", isPresented: Binding(
            get: { deleteErrorMessage != nil },
            set: { if !$0 { deleteErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            if let deleteErrorMessage {
                Text(deleteErrorMessage)
            }
        }
    }

    // MARK: - 左侧液态玻璃边栏

    private var sidebar: some View {
        List(selection: $selection) {
            Section("Profile List") {
                if profileStore.profiles.isEmpty {
                    Text("No Profiles")
                        .font(LG.Typography.bodyRegular)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(profileStore.profiles) { profile in
                        sidebarProfileRow(profile)
                            .tag(SidebarItem.profile(profile.name))
                            .contextMenu {
                                profileContextMenu(profile)
                            }
                    }
                }
            }

            Section("Global") {
                Label("Global Override", systemImage: "gearshape.2")
                    .tag(SidebarItem.globalOverride)

                Label("Runtime Config", systemImage: "doc.plaintext")
                    .tag(SidebarItem.runtimeConfig)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            Button("Open Profiles Folder", systemImage: "folder") {
                ProfileDirectory.open(selecting: nil)
            }
            .font(LG.Typography.bodySmMedium)
            .buttonStyle(LGCardRowButtonStyle())
            .padding(LG.Space.sm)
        }
    }

    private func sidebarProfileRow(_ profile: Profile) -> some View {
        let isActive = profileStore.selectedName == profile.name
        let isUpdating = profileStore.updatingNames.contains(profile.name)

        return HStack(spacing: LG.Space.sm) {
            Group {
                if isActive {
                    LGStatusDot(color: LG.Accent.emerald, size: 7)
                } else {
                    Circle()
                        .strokeBorder(Color.secondary.opacity(0.35), lineWidth: 1)
                        .frame(width: 7, height: 7)
                }
            }
            .frame(width: 12)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: profile.displayName)
                    .font(isActive ? LG.Typography.bodySemibold : LG.Typography.bodyRegular)
                    .foregroundStyle(profile.isDeleted ? .secondary : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
                    .truncationMode(.tail)

                Text(verbatim: profile.subscription?.url.host() ?? (profile.subscription == nil ? ProfileSource.local.title : ProfileSource.subscription.title))
                    .font(LG.Typography.captionRegular)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
            }

            Spacer(minLength: LG.Space.xs)

            if isUpdating {
                ProgressView()
                    .controlSize(.mini)
            }
        }
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private func profileContextMenu(_ profile: Profile) -> some View {
        if !profile.isDeleted {
            if profileStore.selectedName != profile.name {
                Button("Use Profile") {
                    profileStore.selectedName = profile.name
                }
            }

            if profile.subscription != nil {
                Button("Update Profile") {
                    Task { await updateProfileWithNotification(profile) }
                }
                .disabled(profileStore.updatingNames.contains(profile.name))
            }

            Button("Show in Finder") {
                ProfileDirectory.open(selecting: profile.fileURL)
            }

            Divider()

            Button("Delete Profile…", role: .destructive) {
                profilePendingDelete = profile
            }
        }
    }

    // MARK: - 右侧详情区

    @ViewBuilder
    private var detailPane: some View {
        switch selection {
        case .profile(let name):
            if let profile = profileStore.profiles.first(where: { $0.name == name }), !profile.isDeleted {
                profileDetail(profile)
            } else {
                ContentUnavailableView(
                    "Unable to Open Profile",
                    systemImage: "exclamationmark.triangle",
                    description: Text(ProfileError.notFound(name).localizedDescription)
                )
            }

        case .globalOverride:
            VStack(spacing: 0) {
                toolHeader(title: "Global Override", subtitle: "Override.yaml") {
                    Button("Show in Finder") {
                        let url = ConfigOverride.global.url
                        if FileManager.default.fileExists(atPath: url.path) {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        } else {
                            NSWorkspace.shared.open(CoreDirectory.appSupportURL)
                        }
                    }
                    .buttonStyle(
                        LGGlassPillButtonStyle(
                            height: LG.ControlHeight.sm,
                            horizontalPadding: LG.Space.md,
                            usesNativeGlass: true
                        )
                    )
                }
                LGHairlineDivider(inset: 0)
                GlobalOverrideEditor()
            }

        case .runtimeConfig:
            VStack(spacing: 0) {
                toolHeader(title: "Runtime Config", subtitle: core.status.title)
                LGHairlineDivider(inset: 0)
                if let runtimeConfig = core.runtimeConfig {
                    matteEditorContainer {
                        YAMLEditor(
                            text: .constant(runtimeConfig),
                            hint: "Generated by merging the profile, overrides, and app settings. Refreshes automatically when the core reloads."
                        )
                    }
                } else {
                    ContentUnavailableView(
                        "Core Not Running",
                        systemImage: "doc.text",
                        description: Text("The config passed to the core can be viewed once the core is running.")
                    )
                }
            }

        case nil:
            ContentUnavailableView {
                Label("No Profile Selected", systemImage: "doc.text")
            } description: {
                Text("Select a profile from the sidebar, or add a new subscription or local config.")
            } actions: {
                Button("Add Profile") {
                    pendingPrefillURL = nil
                    isAddSheetPresented = true
                }
                .buttonStyle(
                    LGGlassPillButtonStyle(
                        isProminent: true,
                        tint: LG.Accent.blue,
                        height: LG.ControlHeight.md,
                        cornerRadius: LG.Radius.sm,
                        horizontalPadding: LG.Space.lg,
                        usesNativeGlass: true
                    )
                )
            }
        }
    }

    private func profileDetail(_ profile: Profile) -> some View {
        let isReadOnly = profile.subscription != nil
        let isActive = profileStore.selectedName == profile.name
        let isUpdating = profileStore.updatingNames.contains(profile.name)
        let activeBadgeForeground = LG.Accent.readableEmerald(for: colorScheme)

        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: LG.Space.md) {
                HStack(spacing: LG.Space.sm) {
                    Text(verbatim: profile.name)
                        .font(LG.Typography.titleHero)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                        .truncationMode(.tail)

                    if isActive {
                        HStack(spacing: 5) {
                            LGStatusDot(color: LG.Accent.emerald, size: 6)
                            Text("Active")
                                .font(LG.Typography.micro)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .allowsTightening(true)
                        }
                        .foregroundStyle(activeBadgeForeground)
                        .padding(.horizontal, LG.Space.sm)
                        .frame(height: LG.ControlHeight.xs)
                        .background(
                            Capsule(style: .continuous)
                                .fill(LG.Accent.emerald.opacity(colorScheme == .dark ? 0.16 : 0.13))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    LG.Accent.emerald.opacity(
                                        colorSchemeContrast == .increased ? 0.65 : (colorScheme == .dark ? 0.32 : 0.28)
                                    ),
                                    lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
                                )
                        )
                        .fixedSize()
                    }
                    Text(profile.subscription == nil ? ProfileSource.local.title : ProfileSource.subscription.title)
                        .font(LG.Typography.bodySmMedium)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }

                HStack(spacing: LG.Space.md) {
                    LGSegmentedControl(
                        items: ProfileDetailTab.allCases,
                        selection: $selectedTab,
                        height: LG.ControlHeight.sm,
                        activeTint: LG.Accent.blue,
                        compact: true,
                        title: { tab in
                            tab.title(isReadOnly: isReadOnly)
                        }
                    )
                    .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: LG.Space.sm)
                    if profile.subscription != nil && !isActive {
                        GlassEffectContainer(spacing: LG.Space.smMd) {
                            HStack(spacing: LG.Space.smMd) {
                                profileUpdateButton(profile: profile, isUpdating: isUpdating)
                                useProfileButton(profile: profile)
                            }
                        }
                    } else if profile.subscription != nil {
                        profileUpdateButton(profile: profile, isUpdating: isUpdating)
                    } else if !isActive {
                        useProfileButton(profile: profile)
                    }
                }
            }
            .padding(.horizontal, LG.Space.lg)
            .padding(.vertical, LG.Space.md)

            LGHairlineDivider(inset: 0)

            switch selectedTab {
            case .info:
                ProfileInfoTab(
                    profile: profile,
                    onRenamed: { selection = .profile($0) },
                    onRequestDelete: { profilePendingDelete = profile }
                )
                .id("\(profile.name)-info")

            case .content:
                ProfileContentTab(profile: profile)
                    .id("\(profile.name)-content")

            case .override:
                ProfileOverrideTab(profile: profile)
                    .id("\(profile.name)-override")
            }
        }
    }

    private func profileUpdateButton(profile: Profile, isUpdating: Bool) -> some View {
        Button {
            Task { await updateProfileWithNotification(profile) }
        } label: {
            HStack(spacing: 5) {
                if isUpdating {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(LG.Typography.caption)
                }
                Text("Update")
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
            }
        }
        .buttonStyle(
            LGGlassPillButtonStyle(
                height: LG.ControlHeight.sm,
                horizontalPadding: LG.Space.md,
                usesNativeGlass: true
            )
        )
        .disabled(isUpdating)
    }

    private func useProfileButton(profile: Profile) -> some View {
        Button("Use Profile") {
            profileStore.selectedName = profile.name
        }
        .buttonStyle(
            LGGlassPillButtonStyle(
                isProminent: true,
                tint: LG.Accent.blue,
                height: LG.ControlHeight.sm,
                horizontalPadding: LG.Space.md,
                usesNativeGlass: true
            )
        )
    }

    private func toolHeader<Actions: View>(
        title: LocalizedStringKey,
        subtitle: String? = nil,
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) -> some View {
        HStack(spacing: LG.Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(LG.Typography.titleSm)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)

                if let subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle)
                        .font(LG.Typography.captionRegular)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                }
            }

            Spacer()

            actions()
        }
        .padding(.horizontal, LG.Space.lg)
        .padding(.vertical, LG.Space.md)
    }

    // MARK: - 辅助方法

    private func applyWindowRequest() {
        if let profileName = windowRequest.profileName, !profileName.isEmpty {
            selection = .profile(profileName)
            if windowRequest.openEditTab {
                selectedTab = .content
            }
            windowRequest.profileName = nil
            windowRequest.openEditTab = false
        }

        if windowRequest.openAddSheet {
            pendingPrefillURL = windowRequest.prefillSubscriptionURL
            windowRequest.openAddSheet = false
            windowRequest.prefillSubscriptionURL = nil
            isAddSheetPresented = true
        }
    }

    private func syncInitialSelection() {
        if selection == nil {
            selection = defaultProfileSelection()
        }
    }

    private func defaultProfileSelection() -> SidebarItem? {
        if let selected = profileStore.selectedName,
           profileStore.profiles.contains(where: { $0.name == selected }) {
            return .profile(selected)
        }
        if let first = profileStore.profiles.first {
            return .profile(first.name)
        }
        return nil
    }

    private func delete(_ profile: Profile) {
        do {
            try profileStore.delete(profile)
            if selection == .profile(profile.name) {
                selection = defaultProfileSelection()
            }
        } catch {
            deleteErrorMessage = error.localizedDescription
        }
    }

    private func updateProfileWithNotification(_ profile: Profile) async {
        do {
            try await profileStore.update(profile)
            Notifier.post(id: "profile", title: "Profile Updated", body: profile.name)
        } catch {
            Notifier.post(id: "profile", title: "Failed to Update Profile", body: error.localizedDescription)
        }
    }
}

/// 哑光单层阅读/编辑容器：保持 YAML 内容高可读，避免玻璃叠玻璃
private func matteEditorContainer<Content: View>(
    topPadding: CGFloat = LG.Space.lg,
    @ViewBuilder content: () -> Content
) -> some View {
    LGInsetCard(cornerRadius: LG.Radius.lg, padding: 0) {
        content()
            .clipShape(RoundedRectangle(cornerRadius: LG.Radius.lg, style: .continuous))
    }
    .padding(.top, topPadding)
    .padding(.horizontal, LG.Space.lg)
    .padding(.bottom, LG.Space.lg)
}

// MARK: - 详情页签：基本信息

private struct ProfileInfoTab: View {
    private enum Field: Hashable {
        case name
        case subscriptionURL
    }

    let profile: Profile
    let onRenamed: (String) -> Void
    let onRequestDelete: () -> Void

    @Environment(ProfileStore.self) private var profileStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @FocusState private var focusedField: Field?
    @State private var newName: String
    @State private var urlString: String
    @State private var isSaving = false
    @State private var isSavedIndicatorVisible = false
    @State private var errorMessage: String?

    init(profile: Profile, onRenamed: @escaping (String) -> Void, onRequestDelete: @escaping () -> Void) {
        self.profile = profile
        self.onRenamed = onRenamed
        self.onRequestDelete = onRequestDelete
        _newName = State(initialValue: profile.name)
        _urlString = State(initialValue: profile.subscription?.url.absoluteString ?? "")
    }

    private var trimmedName: String {
        newName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 与新增配置一致，只接受公网 HTTPS 链接
    private var subscriptionURL: URL? {
        guard profile.subscription != nil else { return nil }
        return try? SubscriptionURLValidator.validate(urlString)
    }

    private var subscriptionValidationHint: String? {
        guard profile.subscription != nil else { return nil }
        return SubscriptionURLValidator.validationHint(for: urlString)
    }

    private var changedURL: URL? {
        guard let url = subscriptionURL, url != profile.subscription?.url else { return nil }
        return url
    }

    private var isBusy: Bool {
        isSaving || profileStore.updatingNames.contains(profile.name)
    }

    private var isDownloading: Bool {
        profileStore.updatingNames.contains(profile.name) || (isSaving && changedURL != nil)
    }

    private var errorTextColor: Color {
        LG.Accent.readableCoral(for: colorScheme)
    }

    private var canSave: Bool {
        guard !isBusy, !trimmedName.isEmpty else { return false }
        if profile.subscription != nil, subscriptionURL == nil { return false }
        return trimmedName != profile.name || changedURL != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: LG.Space.md) {
                    LGInsetCard(cornerRadius: LG.Radius.lg, padding: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            infoRow(title: "Name") {
                                inputFieldBox(isFocused: focusedField == .name) {
                                    TextField("", text: $newName, prompt: Text("Required, also used as the file name"))
                                        .textFieldStyle(.plain)
                                        .font(LG.Typography.bodyRegular)
                                        .focused($focusedField, equals: .name)
                                }
                            }

                            if let subscription = profile.subscription {
                                LGHairlineDivider(inset: LG.Space.smMd)

                                infoRow(title: "Subscription URL") {
                                    inputFieldBox(isFocused: focusedField == .subscriptionURL) {
                                        TextField("", text: $urlString, prompt: Text(verbatim: "https://"))
                                            .textFieldStyle(.plain)
                                            .font(LG.Typography.bodyRegular)
                                            .focused($focusedField, equals: .subscriptionURL)
                                    }
                                }

                                if errorMessage == nil, let subscriptionValidationHint {
                                    LGHairlineDivider(inset: LG.Space.smMd)

                                    HStack(spacing: LG.Space.sm) {
                                        Image(systemName: "exclamationmark.circle.fill")
                                            .font(LG.Typography.bodySm)
                                            .foregroundStyle(errorTextColor)
                                        Text(subscriptionValidationHint)
                                            .font(LG.Typography.caption)
                                            .foregroundStyle(errorTextColor)
                                    }
                                    .padding(.horizontal, LG.Space.md)
                                    .padding(.vertical, LG.Space.sm)
                                }

                                LGHairlineDivider(inset: LG.Space.smMd)

                                infoRow(title: "Auto Update") {
                                    Picker("Auto Update", selection: Binding(
                                        get: { subscription.interval },
                                        set: { profileStore.setInterval($0, of: profile) }
                                    )) {
                                        // 订阅建议的间隔可能不在预设选项中
                                        let options = Subscription.autoUpdateIntervals.contains(subscription.interval)
                                            ? Subscription.autoUpdateIntervals
                                            : Subscription.autoUpdateIntervals + [subscription.interval]
                                        ForEach(options, id: \.self) { interval in
                                            Text(Subscription.intervalTitle(of: interval)).tag(interval)
                                        }
                                    }
                                    .labelsHidden()
                                    .fixedSize()
                                }

                                LGHairlineDivider(inset: LG.Space.smMd)

                                infoRow(title: "Last Updated") {
                                    Text(subscription.updatedAt.formatted(date: .numeric, time: .shortened))
                                        .font(LG.Typography.bodyRegular.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }

                                if let next = subscription.nextUpdate {
                                    LGHairlineDivider(inset: LG.Space.smMd)
                                    infoRow(title: "Next Scheduled Update") {
                                        Text(next, format: .dateTime.year().month().day().hour().minute())
                                            .font(LG.Typography.bodyRegular.monospacedDigit())
                                    }
                                }
                            }
                        }
                    }
                    .disabled(isBusy)

                    Button {
                        ProfileDirectory.open(selecting: profile.fileURL)
                    } label: {
                        HStack(spacing: LG.Space.sm) {
                            Image(systemName: "folder")
                            Text(verbatim: (profile.fileURL.path as NSString).abbreviatingWithTildeInPath)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: LG.Space.xs)
                            Text("Show in Finder")
                                .foregroundStyle(LG.Accent.readableBlue(for: colorScheme))
                                .fixedSize()
                        }
                        .font(LG.Typography.bodySmMedium)
                        .foregroundStyle(.secondary)
                    }
                    .buttonStyle(LGCardRowButtonStyle())
                    .help(profile.fileURL.path)

                    if let errorMessage {
                        LGInsetCard(cornerRadius: LG.Radius.md, padding: LG.Space.smMd, accentTint: LG.Accent.coral) {
                            HStack(alignment: .top, spacing: LG.Space.sm) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(LG.Typography.body)
                                    .foregroundStyle(errorTextColor)
                                    .padding(.top, 1)

                                Text(errorMessage)
                                    .font(LG.Typography.caption)
                                    .foregroundStyle(errorTextColor)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(LG.Space.xl)
                .frame(maxWidth: .infinity)
            }
            .lgScrollEdgeFade()

            LGHairlineDivider(inset: 0)

            HStack(spacing: LG.Space.smMd) {
                Button("Delete Profile…", role: .destructive, action: onRequestDelete)
                    .foregroundStyle(LG.Accent.readableCoral(for: colorScheme))
                    .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
                    .disabled(isBusy)

                Spacer(minLength: LG.Space.sm)

                if isBusy {
                    HStack(spacing: LG.Space.sm) {
                        ProgressView()
                            .controlSize(.small)
                        Text(isDownloading ? "Downloading…" : "Saving…")
                            .font(LG.Typography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .allowsTightening(true)
                    }
                } else if isSavedIndicatorVisible {
                    HStack(spacing: LG.Space.xs) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(LG.Typography.bodySm)
                            .foregroundStyle(LG.Accent.readableEmerald(for: colorScheme))
                        Text("Saved")
                            .font(LG.Typography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .allowsTightening(true)
                    }
                }

                Button("Save") {
                    Task { await save() }
                }
                .buttonStyle(
                    LGGlassPillButtonStyle(
                        isProminent: true,
                        tint: LG.Accent.blue,
                        height: LG.ControlHeight.sm,
                        horizontalPadding: LG.Space.lg,
                        usesNativeGlass: true
                    )
                )
                .keyboardShortcut("s")
                .disabled(!canSave)
            }
            .padding(.horizontal, LG.Space.lg)
            .padding(.vertical, LG.Space.md)
        }
        .onChange(of: newName) {
            errorMessage = nil
            isSavedIndicatorVisible = false
        }
        .onChange(of: urlString) {
            errorMessage = nil
            isSavedIndicatorVisible = false
        }
    }

    private func inputFieldBox<Content: View>(
        isFocused: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: LG.Radius.xs, style: .continuous)
        return content()
            .padding(.horizontal, LG.Space.smMd)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: LG.ControlHeight.sm)
            .background(
                shape.fill(LG.Surface.inputField(for: colorScheme, reduceTransparency: reduceTransparency))
            )
            .clipShape(shape)
            .overlay {
                if !isFocused {
                    shape.strokeBorder(
                        LG.Border.cardSubtle(for: colorScheme, contrast: colorSchemeContrast),
                        lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
                    )
                }
            }
            .lgInputFocusBorder(isFocused: isFocused, cornerRadius: LG.Radius.xs)
    }

    private func infoRow<Content: View>(title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: LG.Space.md) {
            Text(title)
                .font(LG.Typography.body)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)
                .frame(width: 96, alignment: .leading)

            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, LG.Space.md)
        .padding(.vertical, LG.Space.smMd)
    }

    /// 先检查新名称，再在原名称下更新订阅，最后重命名，避免订阅已更新而名称不可用
    private func save() async {
        errorMessage = nil
        isSavedIndicatorVisible = false
        isSaving = true
        defer { isSaving = false }

        let oldName = profile.name

        do {
            if trimmedName != oldName {
                try profileStore.checkName(trimmedName, excluding: oldName)
            }
            if let url = changedURL {
                try await profileStore.update(profile, from: url)
            }
            if trimmedName != oldName,
               let current = profileStore.profiles.first(where: { $0.name == oldName && !$0.isDeleted }) {
                try profileStore.rename(current, to: trimmedName)
                onRenamed(trimmedName)
            } else {
                isSavedIndicatorVisible = true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 详情页签：配置内容

private struct ProfileContentTab: View {
    let profile: Profile

    @Environment(CoreManager.self) private var core
    @Environment(ProfileStore.self) private var profileStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var text = ""
    @State private var savedText = ""
    @State private var isLoaded = false
    @State private var loadError: String?

    private var isReadOnly: Bool {
        profile.subscription != nil
    }

    private var hint: LocalizedStringKey {
        isReadOnly
            ? "Remote profiles are read-only. Use a profile override to make changes."
            : "The profile itself and the result of applying overrides are validated before saving."
    }

    var body: some View {
        let saveAction: (() async throws -> Void)? = isReadOnly ? nil : { try await save() }

        Group {
            if let loadError {
                ContentUnavailableView("Unable to Open Profile", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if isLoaded {
                let badgeTint = isReadOnly ? LG.Accent.amber : LG.Accent.emerald
                let badgeForeground = isReadOnly
                    ? LG.Accent.readableAmber(for: colorScheme)
                    : LG.Accent.readableEmerald(for: colorScheme)

                VStack(spacing: 0) {
                    HStack(spacing: LG.Space.sm) {
                        Text(verbatim: profile.fileURL.lastPathComponent)
                            .font(LG.Typography.monoBody)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Text(isReadOnly ? "Read-only" : "Editable")
                            .font(LG.Typography.micro)
                            .foregroundStyle(badgeForeground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .allowsTightening(true)
                            .padding(.horizontal, LG.Space.sm)
                            .frame(height: LG.ControlHeight.xs)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(badgeTint.opacity(colorScheme == .dark ? 0.16 : 0.14))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        badgeTint.opacity(
                                            colorSchemeContrast == .increased ? 0.65 : (colorScheme == .dark ? 0.32 : 0.28)
                                        ),
                                        lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
                                    )
                            )
                            .fixedSize()

                        Spacer()

                        Button("Show in Finder") {
                            ProfileDirectory.open(selecting: profile.fileURL)
                        }
                        .buttonStyle(
                            LGGlassPillButtonStyle(
                                height: LG.ControlHeight.sm,
                                horizontalPadding: LG.Space.md,
                                usesNativeGlass: true
                            )
                        )
                    }
                    .padding(.horizontal, LG.Space.lg)
                    .padding(.top, LG.Space.md)

                    matteEditorContainer(topPadding: LG.Space.smMd) {
                        YAMLEditor(
                            text: $text,
                            hint: hint,
                            hasChanges: text != savedText,
                            onRevert: { text = savedText },
                            save: saveAction
                        )
                    }
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear(perform: load)
        .onChange(of: profile.subscription?.updatedAt) {
            if text == savedText {
                load()
            }
        }
    }

    private func load() {
        loadError = nil
        do {
            let content = try String(contentsOf: profile.fileURL, encoding: .utf8)
            savedText = content
            text = content
            isLoaded = true
        } catch {
            NSLog("读取配置失败：\(error)")
            loadError = ProfileError.readFailed.localizedDescription
        }
    }

    private func save() async throws {
        try await profileStore.saveContent(text, of: profile)
        savedText = text
        if profileStore.selectedName == profile.name {
            core.reload()
        }
    }
}

// MARK: - 详情页签：配置覆写

private struct ProfileOverrideTab: View {
    let profile: Profile

    @Environment(CoreManager.self) private var core
    @Environment(ProfileStore.self) private var profileStore

    @State private var text: String
    @State private var savedText: String

    init(profile: Profile) {
        self.profile = profile
        let initial = ConfigOverride.profile(profile.name).load()
        _text = State(initialValue: initial)
        _savedText = State(initialValue: initial)
    }

    var body: some View {
        matteEditorContainer {
            YAMLEditor(
                text: $text,
                hint: ConfigOverride.profile(profile.name).hint,
                hasChanges: text != savedText,
                onRevert: { text = savedText },
                save: save
            )
        }
    }

    private func save() async throws {
        try await profileStore.saveOverride(text, of: profile)
        savedText = text
        if profileStore.selectedName == profile.name {
            core.reload()
        }
    }
}

// MARK: - 全局覆写

private struct GlobalOverrideEditor: View {
    @Environment(CoreManager.self) private var core

    @State private var text: String
    @State private var savedText: String

    init() {
        let initial = ConfigOverride.global.load()
        _text = State(initialValue: initial)
        _savedText = State(initialValue: initial)
    }

    var body: some View {
        matteEditorContainer {
            YAMLEditor(
                text: $text,
                hint: ConfigOverride.global.hint,
                hasChanges: text != savedText,
                onRevert: { text = savedText },
                save: save
            )
        }
    }

    private func save() async throws {
        try ConfigOverride.global.save(text)
        savedText = text
        core.reload()
    }
}
