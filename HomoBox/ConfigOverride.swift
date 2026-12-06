//
//  ConfigOverride.swift
//  HomoBox
//

import SwiftUI
import Yams

enum ConfigOverrideError: LocalizedError {
    case invalidYAML(String)
    case notMapping
    case saveFailed

    var errorDescription: String? {
        switch self {
        case .invalidYAML(let detail): String(localized: "Invalid YAML: \(detail)")
        case .notMapping: String(localized: "The override must be a YAML mapping (key: value)")
        case .saveFailed: String(localized: "Unable to save the override file")
        }
    }
}

/// 用户自定义的覆写：配置覆写只对单个配置生效，全局覆写对所有配置生效；
/// 生成最终配置时先合并配置覆写，再合并全局覆写
nonisolated enum ConfigOverride {
    case global
    case profile(String)

    static let overridesURL = CoreDirectory.appSupportURL.appending(path: "Overrides", directoryHint: .isDirectory)
    static let globalURL = CoreDirectory.appSupportURL.appending(path: "Override.yaml", directoryHint: .notDirectory)

    /// 都放在配置目录之外，不会被当成配置
    var url: URL {
        switch self {
        case .global:
            Self.globalURL
        case .profile(let name):
            Self.overridesURL.appending(path: "\(name).yaml", directoryHint: .notDirectory)
        }
    }

    var hint: LocalizedStringKey {
        switch self {
        case .global:
            "Applies to all profiles, merged after the profile override. For lists, use +key to prepend and key+ to append."
        case .profile:
            "Applies only to this profile, merged before the global override. For lists, use +key to prepend and key+ to append."
        }
    }

    func load() -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    /// 检查 YAML 映射格式后保存，内容无效时不写入
    func save(_ text: String) throws {
        _ = try Self.parse(text)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSLog("保存覆写失败：\(error)")
            throw ConfigOverrideError.saveFailed
        }
    }

    /// 合并到 YAML 配置中
    func apply(to root: inout Node.Mapping) throws {
        Self.merge(try Self.parse(load()), into: &root)
    }

    /// 配置重命名时随之移动配置覆写；目标位置残留的旧覆写会被替换
    static func renameProfileOverride(from oldName: String, to newName: String) {
        let source = profile(oldName).url
        let destination = profile(newName).url
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        _ = FileManager.moveItemAllowingCaseChange(at: source, to: destination)
    }

    /// 删除配置已不存在的配置覆写，避免之后同名的配置沿用未经校验的覆写
    static func removeProfileOverrides(except names: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: overridesURL,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        )) ?? []
        for file in files where !names.contains(file.deletingPathExtension().lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// 空白或只有注释时返回空映射
    static func parse(_ text: String) throws -> Node.Mapping {
        let node: Node?
        do {
            node = try Yams.compose(yaml: text)
        } catch {
            throw ConfigOverrideError.invalidYAML(String(describing: error))
        }
        guard let node else { return [:] }
        guard case .mapping(let mapping) = node else { throw ConfigOverrideError.notMapping }
        return mapping
    }

    /// 深度合并：映射逐键递归合并，其余值直接替换；
    /// 列表可用 `+key` 插入到原列表之前、`key+` 追加到原列表之后，例如 `+rules` 让自定义规则优先匹配
    static func merge(_ override: Node.Mapping, into base: inout Node.Mapping) {
        for (keyNode, value) in override {
            guard let key = keyNode.string else {
                base[keyNode] = value
                continue
            }

            if let items = value.sequence, key.count > 1, key.hasPrefix("+") {
                let name = String(key.dropFirst())
                base[name] = .sequence(Node.Sequence(Array(items) + Array(base[name]?.sequence ?? [])))
            } else if let items = value.sequence, key.count > 1, key.hasSuffix("+") {
                let name = String(key.dropLast())
                base[name] = .sequence(Node.Sequence(Array(base[name]?.sequence ?? []) + Array(items)))
            } else if let mapping = value.mapping, var existing = base[key]?.mapping {
                merge(mapping, into: &existing)
                base[key] = .mapping(existing)
            } else {
                base[key] = value
            }
        }
    }
}
