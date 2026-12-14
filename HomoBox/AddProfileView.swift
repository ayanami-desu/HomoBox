//
//  AddProfileView.swift
//  HomoBox
//
//  新增配置弹窗：支持预填订阅链接并按 macOS 26 Liquid Glass 规范渲染单层内嵌卡与玻璃按钮
//

import SwiftUI
import UniformTypeIdentifiers

enum ProfileSource: String, CaseIterable, Identifiable {
    case subscription
    case local

    var id: Self { self }

    var title: String {
        switch self {
        case .subscription: String(localized: "Subscription")
        case .local: String(localized: "Local File")
        }
    }
}

struct AddProfileView: View {
    private enum Field: Hashable {
        case subscriptionURL
        case name
    }

    var initialSubscriptionURL: String? = nil
    var onAdded: ((String) -> Void)? = nil

    @Environment(ProfileStore.self) private var profileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @FocusState private var focusedField: Field?
    @State private var source: ProfileSource
    @State private var urlString: String
    @State private var fileURL: URL?
    @State private var isImporterPresented = false
    @State private var name: String
    @State private var isLoading = false
    @State private var errorMessage: String?

    init(initialSubscriptionURL: String? = nil, onAdded: ((String) -> Void)? = nil) {
        self.initialSubscriptionURL = initialSubscriptionURL
        self.onAdded = onAdded

        let trimmed = initialSubscriptionURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        _source = State(initialValue: .subscription)
        _urlString = State(initialValue: trimmed)
        _name = State(initialValue: trimmed.isEmpty ? "" : Self.inferredName(from: trimmed))
    }

    private var subscriptionURL: URL? {
        try? SubscriptionURLValidator.validate(urlString)
    }

    private var subscriptionValidationHint: String? {
        SubscriptionURLValidator.validationHint(for: urlString)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canAdd: Bool {
        guard !isLoading, !trimmedName.isEmpty else { return false }
        switch source {
        case .subscription: return subscriptionURL != nil
        case .local: return fileURL != nil
        }
    }

    private var errorTextColor: Color {
        LG.Accent.readableCoral(for: colorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LG.Space.lg) {
            header

            LGSegmentedControl(
                items: ProfileSource.allCases,
                selection: $source,
                height: LG.ControlHeight.sm,
                activeTint: LG.Accent.blue,
                compact: false,
                equalWidth: true,
                title: { $0.title }
            )
            .disabled(isLoading)

            LGInsetCard(cornerRadius: LG.Radius.lg, padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    switch source {
                    case .subscription:
                        formRow(title: "Subscription URL") {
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

                    case .local:
                        formRow(title: "Config File") {
                            HStack(spacing: LG.Space.sm) {
                                Text(fileURL?.lastPathComponent ?? String(localized: "None Selected"))
                                    .font(LG.Typography.bodyRegular)
                                    .foregroundStyle(fileURL == nil ? .secondary : .primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                // 处于 LGInsetCard 内部，保持 usesNativeGlass: false 避免玻璃叠玻璃
                                Button("Choose…") {
                                    isImporterPresented = true
                                }
                                .buttonStyle(
                                    LGGlassPillButtonStyle(
                                        height: LG.ControlHeight.sm,
                                        horizontalPadding: LG.Space.smMd,
                                        usesNativeGlass: false
                                    )
                                )
                            }
                        }
                    }

                    LGHairlineDivider(inset: LG.Space.smMd)

                    formRow(title: "Name") {
                        inputFieldBox(isFocused: focusedField == .name) {
                            TextField("", text: $name, prompt: Text("Required, also used as the file name"))
                                .textFieldStyle(.plain)
                                .font(LG.Typography.bodyRegular)
                                .focused($focusedField, equals: .name)
                        }
                    }
                }
            }
            .disabled(isLoading)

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

            LGHairlineDivider(inset: 0)

            HStack(spacing: LG.Space.smMd) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                    Text(source == .subscription ? "Downloading…" : "Validating…")
                        .font(LG.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                }

                Spacer(minLength: LG.Space.sm)

                GlassEffectContainer(spacing: LG.Space.smMd) {
                    HStack(spacing: LG.Space.smMd) {
                        Button("Cancel", role: .cancel) {
                            dismiss()
                        }
                        .buttonStyle(
                            LGGlassPillButtonStyle(
                                height: LG.ControlHeight.md,
                                cornerRadius: LG.Radius.sm,
                                horizontalPadding: LG.Space.lg,
                                usesNativeGlass: true
                            )
                        )
                        .keyboardShortcut(.cancelAction)

                        Button("Add") {
                            Task { await add() }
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
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canAdd)
                    }
                }
            }
        }
        .padding(LG.Space.xl)
        .frame(width: 440)
        .onChange(of: source) {
            errorMessage = nil
        }
        .onChange(of: urlString) {
            errorMessage = nil
        }
        .onChange(of: name) {
            errorMessage = nil
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.yaml]
        ) { result in
            switch result {
            case .success(let url):
                fileURL = url
                // 默认沿用原始文件名，用户可再修改
                name = url.deletingPathExtension().lastPathComponent
                errorMessage = nil
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
    }

    private var header: some View {
        HStack(spacing: LG.Space.md) {
            Image(systemName: "doc.badge.plus")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(LG.Accent.readableBlue(for: colorScheme))
                .frame(width: LG.ControlHeight.md, height: LG.ControlHeight.md)
                .background(
                    RoundedRectangle(cornerRadius: LG.Radius.md, style: .continuous)
                        .fill(LG.Accent.blue.opacity(colorScheme == .dark ? 0.18 : 0.13))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LG.Radius.md, style: .continuous)
                        .strokeBorder(LG.Accent.blue.opacity(colorScheme == .dark ? 0.30 : 0.22), lineWidth: 0.5)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text("Add Profile")
                    .font(LG.Typography.cta)

                Text("Import a subscription link or local YAML config.")
                    .font(LG.Typography.captionRegular)
                    .foregroundStyle(.secondary)
            }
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

    private func formRow<Content: View>(title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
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

    /// 从订阅 URL 推断默认配置名，并清理文件名中不允许的字符
    private static func inferredName(from rawString: String) -> String {
        guard let url = URL(string: rawString) else { return "" }

        let candidate: String
        let ext = url.pathExtension.lowercased()
        if ext == "yaml" || ext == "yml" {
            candidate = url.deletingPathExtension().lastPathComponent
        } else if let host = url.host(percentEncoded: false), !host.isEmpty {
            candidate = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        } else {
            candidate = ""
        }

        var sanitized = candidate
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        while sanitized.hasPrefix(".") {
            sanitized.removeFirst()
        }
        return sanitized
    }

    private func add() async {
        let name = trimmedName
        errorMessage = nil

        do {
            switch source {
            case .subscription:
                guard let url = subscriptionURL else { return }
                isLoading = true
                defer { isLoading = false }
                try await profileStore.addSubscription(url: url, name: name)
            case .local:
                guard let fileURL else { return }
                isLoading = true
                defer { isLoading = false }
                try await profileStore.importLocal(fileURL: fileURL, name: name)
            }
            onAdded?(name)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    AddProfileView()
        .environment(ProfileStore())
}
