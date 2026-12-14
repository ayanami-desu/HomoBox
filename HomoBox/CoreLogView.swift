//
//  CoreLogView.swift
//  HomoBox
//
//  实时查看当前内核日志（tail Home/mihomo.log），按 macOS 26 Liquid Glass 规范升级工具栏与哑光阅读卡片
//

import SwiftUI

/// 实时查看当前内核输出，窗口打开期间持续追加新内容
struct CoreLogView: View {
    static let windowID = "core-log"

    @Environment(\.dismiss) private var dismiss
    @State private var tail = LogTail(url: CoreDirectory.logURL)
    @State private var searchQuery = ""

    private var trimmedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func computeFilteredLines(for query: String) -> [Substring] {
        guard !query.isEmpty else { return [] }
        return tail.text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        let query = trimmedQuery
        let matchedLines = computeFilteredLines(for: query)
        let displayedText = query.isEmpty ? tail.text : matchedLines.joined(separator: "\n")

        VStack(alignment: .leading, spacing: 0) {
            LGInsetCard(cornerRadius: LG.Radius.lg, padding: LG.Space.xs) {
                ZStack {
                    LogTextView(
                        text: displayedText,
                        generation: tail.generation,
                        filterToken: query
                    )
                    .clipShape(RoundedRectangle(cornerRadius: LG.Radius.concentric(outer: LG.Radius.lg, inset: LG.Space.xs), style: .continuous))

                    if tail.text.isEmpty {
                        VStack(spacing: LG.Space.sm) {
                            Image(systemName: "terminal")
                                .font(LG.Typography.titleSm)
                                .foregroundStyle(.tertiary)
                            Text("No logs yet")
                                .font(LG.Typography.bodyRegular)
                                .foregroundStyle(.secondary)
                        }
                    } else if !query.isEmpty, matchedLines.isEmpty {
                        VStack(spacing: LG.Space.sm) {
                            Image(systemName: "magnifyingglass")
                                .font(LG.Typography.titleSm)
                                .foregroundStyle(.tertiary)
                            Text("No matching logs")
                                .font(LG.Typography.bodyRegular)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, LG.Space.lg)
            .padding(.vertical, LG.Space.md)
            .frame(minWidth: 680, minHeight: 420)

            LGHairlineDivider(inset: 0)

            HStack(spacing: LG.Space.md) {
                Button(action: showInFinder) {
                    Label {
                        Text(verbatim: CoreDirectory.logURL.lastPathComponent)
                    } icon: {
                        Image(systemName: "folder")
                    }
                }
                .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
                .help("Show in Finder")

                Text(verbatim: LG.formatBytes(tail.fileSize))
                if query.isEmpty {
                    Text("\(tail.lineCount) lines")
                } else {
                    Text("\(matchedLines.count) of \(tail.lineCount) lines")
                        .foregroundStyle(.primary)
                }
                Spacer(minLength: LG.Space.sm)
                Text("Cleared each time the core starts. Refreshes automatically.")
                    .lineLimit(2)
                Button("Clear View", systemImage: "trash", action: tail.clearView)
                    .buttonStyle(LGCardRowButtonStyle(expandsWidth: false))
                    .fixedSize()
                    .disabled(tail.text.isEmpty)
                    .help("Clear displayed logs without modifying the log file.")
            }
            .font(LG.Typography.bodySmMedium.monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(.horizontal, LG.Space.lg)
            .padding(.vertical, LG.Space.xs)
        }
        .navigationTitle("Core Log")
        .searchable(text: $searchQuery, placement: .toolbar, prompt: "Search logs…")
        .onExitCommand {
            if searchQuery.isEmpty {
                dismiss()
            } else {
                searchQuery = ""
            }
        }
        .onAppear {
            tail.start()
        }
        .onDisappear { tail.stop() }
    }

    private func showInFinder() {
        CoreDirectory.createIfNeeded()
        if FileManager.default.fileExists(atPath: CoreDirectory.logURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([CoreDirectory.logURL])
        } else {
            NSWorkspace.shared.open(CoreDirectory.homeURL)
        }
    }
}

/// 定时读取日志文件新增的内容；内核每次启动都会重建日志文件，发现文件被替换或变短时从头读取
@Observable
private final class LogTail {
    /// 只保留末尾这么多字符，避免长时间运行后占用过多内存
    private static let maxLength = 1 << 20

    private(set) var text = ""
    private(set) var fileSize: Int64 = 0
    private(set) var lineCount = 0
    /// 内容被整体替换（而非追加）时递增，供视图区分追加与重建
    private(set) var generation = 0

    @ObservationIgnored private var url: URL
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var fileNumber: UInt64?
    @ObservationIgnored private var offset: UInt64 = 0
    /// 尚未凑成完整一行的字节，避免截断多字节字符
    @ObservationIgnored private var pending = Data()

    init(url: URL) {
        self.url = url
    }

    func start() {
        guard timer == nil else { return }
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func clearView() {
        guard !text.isEmpty else { return }
        text = ""
        lineCount = 0
        generation += 1
    }

    private func poll() {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let number = (attributes?[.systemFileNumber] as? NSNumber)?.uint64Value
        let size = (attributes?[.size] as? NSNumber)?.uint64Value ?? 0
        if fileSize != Int64(size) { fileSize = Int64(size) }

        if number != fileNumber || size < offset {
            fileNumber = number
            offset = size > UInt64(Self.maxLength) ? size - UInt64(Self.maxLength) : 0
            pending = Data()
            clearView()
        }
        guard size > offset, let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }

        guard (try? handle.seek(toOffset: offset)) != nil,
              let data = try? handle.readToEnd(), !data.isEmpty
        else { return }
        offset += UInt64(data.count)
        pending.append(data)

        guard let lastNewline = pending.lastIndex(of: UInt8(ascii: "\n")) else { return }
        let lines = String(decoding: pending[...lastNewline], as: UTF8.self)
        pending = Data(pending[pending.index(after: lastNewline)...])
        append(lines)
    }

    private func append(_ lines: String) {
        text += lines
        lineCount += lines.utf8.count { $0 == 10 }
        guard text.utf16.count > Self.maxLength else { return }
        // 超出上限时丢掉前一半，从完整的一行开始
        var start = text.index(text.endIndex, offsetBy: -Self.maxLength / 2)
        if let newline = text[start...].firstIndex(of: "\n") {
            start = text.index(after: newline)
        }
        text = String(text[start...])
        lineCount = text.utf8.count { $0 == 10 }
        generation += 1
    }
}

/// 只读的等宽文本视图；未过滤且仅追加时增量写入，并在原本位于底部时保持滚动到底部
private struct LogTextView: NSViewRepresentable {
    var text: String
    var generation: Int
    var filterToken: String = ""

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true

        let textView = scrollView.documentView as! NSTextView
        textView.isEditable = false
        textView.isRichText = false
        textView.drawsBackground = false
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textContainerInset = NSSize(width: 12, height: 10)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView
        let coordinator = context.coordinator
        let length = text.utf16.count
        guard generation != coordinator.generation
            || length != coordinator.length
            || filterToken != coordinator.filterToken
        else { return }

        let clipView = scrollView.contentView
        let isAtBottom = clipView.bounds.maxY >= textView.frame.maxY - 20

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 2.5

        let attributes: [NSAttributedString.Key: Any] = [
            .font: textView.font as Any,
            .foregroundColor: NSColor.textColor,
            .paragraphStyle: paragraphStyle,
        ]
        if filterToken.isEmpty,
           coordinator.filterToken.isEmpty,
           generation == coordinator.generation,
           length > coordinator.length {
            let added = (text as NSString).substring(from: coordinator.length)
            textView.textStorage?.append(NSAttributedString(string: added, attributes: attributes))
        } else {
            textView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes))
        }
        coordinator.generation = generation
        coordinator.length = length
        coordinator.filterToken = filterToken

        if isAtBottom {
            textView.scrollToEndOfDocument(nil)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var generation = 0
        var length = 0
        var filterToken = ""
    }
}
