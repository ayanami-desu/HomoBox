//
//  CodeEditor.swift
//  HomoBox
//

import SwiftUI

/// 内嵌于配置管理窗口的编辑器骨架：顶部等宽文本框，底部状态/错误提示与操作按钮；不提供 save 时为只读查看
struct CodeEditorView: View {
    @Binding var text: String
    var hint: LocalizedStringKey
    var hasChanges = false
    var format: ((String) throws -> String)?
    var onRevert: (() -> Void)?
    var save: (() async throws -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @State private var isSaving = false
    @State private var isSavedIndicatorVisible = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CodeTextView(text: $text, isEditable: save != nil && !isSaving)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            LGHairlineDivider(inset: 0)

            HStack(alignment: .center, spacing: LG.Space.smMd) {
                if isSaving {
                    HStack(spacing: LG.Space.sm) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Validating…")
                            .font(LG.Typography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .allowsTightening(true)
                    }
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(LG.Typography.bodySm)
                        .foregroundStyle(LG.Accent.readableCoral(for: colorScheme))
                        .lineLimit(3)
                        .textSelection(.enabled)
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
                } else {
                    Text(hint)
                        .font(LG.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                }

                Spacer(minLength: LG.Space.sm)

                if let save {
                    // 处于 LGInsetCard 内嵌卡内部，所有按钮严格 usesNativeGlass: false 避免玻璃叠玻璃
                    HStack(spacing: LG.Space.sm) {
                        if let format {
                            Button("Format") {
                                performFormat(format)
                            }
                            .buttonStyle(
                                LGGlassPillButtonStyle(
                                    height: LG.ControlHeight.sm,
                                    horizontalPadding: LG.Space.md,
                                    usesNativeGlass: false
                                )
                            )
                            .keyboardShortcut("f", modifiers: [.shift, .option])
                            .disabled(isSaving)
                        }

                        if let onRevert {
                            Button("Revert") {
                                errorMessage = nil
                                isSavedIndicatorVisible = false
                                onRevert()
                            }
                            .buttonStyle(
                                LGGlassPillButtonStyle(
                                    height: LG.ControlHeight.sm,
                                    horizontalPadding: LG.Space.md,
                                    usesNativeGlass: false
                                )
                            )
                            .disabled(!hasChanges || isSaving)
                        }

                        Button("Save") {
                            Task { await performSave(save) }
                        }
                        .buttonStyle(
                            LGGlassPillButtonStyle(
                                isProminent: true,
                                tint: LG.Accent.blue,
                                height: LG.ControlHeight.sm,
                                horizontalPadding: LG.Space.lg,
                                usesNativeGlass: false
                            )
                        )
                        .keyboardShortcut("s")
                        .disabled(!hasChanges || isSaving)
                    }
                }
            }
            .padding(.horizontal, LG.Space.md)
            .padding(.vertical, LG.Space.smMd)
        }
        .onChange(of: text) {
            errorMessage = nil
            if hasChanges {
                isSavedIndicatorVisible = false
            }
        }
    }

    private func performFormat(_ format: (String) throws -> String) {
        errorMessage = nil
        do {
            let formatted = try format(text)
            if formatted != text {
                text = formatted
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func performSave(_ save: () async throws -> Void) async {
        errorMessage = nil
        isSavedIndicatorVisible = false
        isSaving = true
        defer { isSaving = false }
        do {
            try await save()
            isSavedIndicatorVisible = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// 基于 NSTextView 的等宽文本编辑器，关闭智能引号等替换，避免破坏配置语法
private struct CodeTextView: NSViewRepresentable {
    @Binding var text: String
    var isEditable: Bool

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true

        let textView = scrollView.documentView as! NSTextView
        textView.delegate = context.coordinator
        textView.string = text
        textView.isEditable = isEditable
        textView.drawsBackground = false
        textView.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.textContainerInset = NSSize(width: LG.Space.md, height: LG.Space.smMd)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.text = $text
        let textView = scrollView.documentView as! NSTextView
        if textView.string != text {
            if isEditable, textView.isEditable {
                // 外部更新（如格式化）走 NSTextView 编辑管线，保留 ⌘Z 撤销能力
                let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
                let previousSelection = textView.selectedRange()
                if textView.shouldChangeText(in: fullRange, replacementString: text) {
                    context.coordinator.isApplyingExternalChange = true
                    textView.replaceCharacters(in: fullRange, with: text)
                    textView.didChangeText()
                    context.coordinator.isApplyingExternalChange = false
                    let clampedLocation = min(previousSelection.location, (text as NSString).length)
                    textView.setSelectedRange(NSRange(location: clampedLocation, length: 0))
                } else {
                    textView.string = text
                }
            } else {
                textView.string = text
            }
        }
        textView.isEditable = isEditable
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        var isApplyingExternalChange = false

        init(text: Binding<String>) {
            self.text = text
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingExternalChange,
                  let textView = notification.object as? NSTextView,
                  text.wrappedValue != textView.string
            else { return }
            text.wrappedValue = textView.string
        }
    }
}
