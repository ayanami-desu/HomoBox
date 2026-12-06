//
//  Core.swift
//  HomoBox
//

import AppKit
import Observation
import os

nonisolated enum CoreDirectory {
    static let binaryName = "mihomo"

    /// ~/Library/Application Support/<Bundle ID>
    static var appSupportURL: URL {
        URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "HomoBox", directoryHint: .isDirectory)
    }

    /// ~/Library/Application Support/<Bundle ID>/Core
    /// 启用 App Sandbox 时会被重定向到 ~/Library/Containers/<Bundle ID>/Data/Library/Application Support/...
    static var url: URL {
        appSupportURL.appending(path: "Core", directoryHint: .isDirectory)
    }

    static var binaryURL: URL {
        url.appending(path: binaryName, directoryHint: .notDirectory)
    }

    /// 内核工作目录，存放 Geo 数据、规则集、缓存、面板等
    static var homeURL: URL {
        appSupportURL.appending(path: "Home", directoryHint: .isDirectory)
    }

    /// 内核输出日志，每次启动时清空
    static var logURL: URL {
        homeURL.appending(path: "\(binaryName).log", directoryHint: .notDirectory)
    }

    @discardableResult
    static func createIfNeeded() -> Bool {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: homeURL, withIntermediateDirectories: true)
            return true
        } catch {
            NSLog("创建内核目录失败：\(error)")
            return false
        }
    }

    @MainActor
    static func open() {
        guard createIfNeeded() else { return }
        NSWorkspace.shared.open(url)
    }

    /// 自带内核的版本把内核可执行文件放在 Resources 中，内核目录中缺少对应文件时复制过去；
    /// 已有文件时不覆盖，以免替换用户自己放入的版本
    static func installBundledIfNeeded() {
        let destination = binaryURL
        guard let bundled = Bundle.main.url(forResource: binaryName, withExtension: nil),
              !FileManager.default.fileExists(atPath: destination.path),
              createIfNeeded()
        else { return }

        // 先复制到临时文件再移动，避免版本监听读到不完整的文件
        let temporary = url.appending(path: ".\(binaryName)-\(UUID().uuidString)", directoryHint: .notDirectory)
        do {
            try FileManager.default.copyItem(at: bundled, to: temporary)
            // 从未移除隔离属性的应用中复制出来时会带上隔离属性
            removexattr(temporary.path, "com.apple.quarantine", 0)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: temporary.path)
            try FileManager.default.moveItem(at: temporary, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            NSLog("复制自带内核 \(binaryName) 失败：\(error)")
        }
    }
}

nonisolated enum CoreLog {
    /// 取输出中最后一条错误（`level=fatal msg="Parse config error: ..."`）
    static func lastError(in text: String) -> String? {
        let line = text.split(whereSeparator: \.isNewline).last {
            $0.contains("level=fatal") || $0.contains("level=error")
        }
        guard let line, let start = line.range(of: "msg=\"") else { return nil }
        var message = line[start.upperBound...]
        if message.hasSuffix("\"") {
            message = message.dropLast()
        }
        return message.replacingOccurrences(of: "\\\"", with: "\"")
    }
}

/// 记录当前进程正在运行的短生命周期辅助子进程（版本读取、配置校验），
/// 避免启动内核时的残留清理将其误杀（setuid root 子进程无法用 proc_pidinfo 查父 PID）
nonisolated enum CoreHelperProcesses {
    private static let lock = OSAllocatedUnfairLock(initialState: Set<pid_t>())

    static func run(_ process: Process) throws -> pid_t {
        try lock.withLock { pids in
            try process.run()
            let pid = process.processIdentifier
            pids.insert(pid)
            return pid
        }
    }

    static func unregister(_ pid: pid_t) {
        lock.withLock { _ = $0.remove(pid) }
    }

    static func contains(_ pid: pid_t) -> Bool {
        lock.withLock { $0.contains(pid) }
    }
}

/// 读取 mihomo 内核版本，并监听内核目录变化以自动刷新
@Observable
final class CoreVersionMonitor {
    private(set) var version: String?

    @ObservationIgnored private var source: DispatchSourceFileSystemObject?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    init() {
        startMonitoring()
        refresh()
    }

    func refresh() {
        refreshTask?.cancel()
        refreshTask = Task {
            let updated = await Self.readVersion()
            guard !Task.isCancelled else { return }
            self.version = updated
        }
    }

    private func startMonitoring() {
        guard CoreDirectory.createIfNeeded() else { return }
        let fd = open(CoreDirectory.url.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.refresh()
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        self.source = source
    }

    @concurrent
    private nonisolated static func readVersion() async -> String? {
        let binary = CoreDirectory.binaryURL
        guard FileManager.default.isExecutableFile(atPath: binary.path) else { return nil }

        let process = Process()
        let pipe = Pipe()
        process.executableURL = binary
        process.arguments = ["-v"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let pid: pid_t
        do {
            pid = try CoreHelperProcesses.run(process)
        } catch {
            NSLog("运行内核 mihomo 失败：\(error)")
            return nil
        }
        defer { CoreHelperProcesses.unregister(pid) }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            NSLog("读取内核 mihomo 版本失败：status=\(process.terminationStatus), reason=\(process.terminationReason.rawValue)")
            return nil
        }

        let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let fields = output.split(whereSeparator: \.isWhitespace)
        return fields.count > 2 ? String(fields[2]) : nil
    }
}
