//
//  RepoClient.swift
//  Debox
//

import Foundation

nonisolated enum RepoClient {
    enum FetchError: LocalizedError {
        case invalidURL
        case noIndex
        case http(Int)
        case network(String)

        var errorDescription: String? {
            switch self {
            case .invalidURL: return "源地址无效"
            case .noIndex: return "未找到软件包索引（Packages）"
            case .http(let code): return "服务器返回 HTTP \(code)"
            case .network(let message): return "网络错误：\(message)"
            }
        }
    }

    // MARK: - URL normalization

    nonisolated static func normalizedBase(_ input: String) -> String? {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if !value.contains("://") { value = "https://" + value }
        guard var components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty else { return nil }
        components.fragment = nil
        components.query = nil
        var string = components.string ?? value
        while string.hasSuffix("/") { string.removeLast() }
        return string
    }

    // MARK: - Networking

    nonisolated static func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("Debox/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw FetchError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw FetchError.network("无效响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw FetchError.http(http.statusCode)
        }
        return data
    }

    // MARK: - Index

    nonisolated static func fetchIndex(base: String, sourceID: UUID) async throws -> (packages: [DebPackage], label: String?) {
        let normalized = normalizedBase(base) ?? base
        var baseString = normalized
        if !baseString.hasSuffix("/") { baseString += "/" }
        guard let baseURL = URL(string: baseString) else { throw FetchError.invalidURL }

        // Flat Cydia repository: Packages[.gz|.bz2|.xz] at the repository root.
        for name in ["Packages.gz", "Packages", "Packages.bz2", "Packages.xz"] {
            guard let url = URL(string: name, relativeTo: baseURL) else { continue }
            guard let data = try? await fetch(url),
                  let text = decompressText(data, name: name),
                  text.contains("Package:") else { continue }
            let packages = parsePackages(text, sourceID: sourceID, base: normalized)
            if !packages.isEmpty {
                let label = await fetchLabel(baseURL: baseURL)
                return (packages, label)
            }
        }

        // APT repository: <dists>/<component>/binary-<arch>/Packages[.gz...]
        var candidates: [DistInfo] = []
        if let fields = await releaseFields(path: "dists/stable/Release", baseURL: baseURL),
           let info = distInfo(fields: fields, path: "dists/stable") {
            candidates.append(info)
        }
        if candidates.isEmpty {
            let suites = await discoverDirectories(path: "dists/", baseURL: baseURL)
            for suite in suites {
                if let fields = await releaseFields(path: "dists/\(suite)/Release", baseURL: baseURL),
                   let info = distInfo(fields: fields, path: "dists/\(suite)") {
                    candidates.append(info)
                }
                // Versioned suite, e.g. dists/ios/550.58/Release
                let versions = await discoverDirectories(path: "dists/\(suite)/", baseURL: baseURL)
                let ordered = versions.sorted { compareVersion($0, $1) == .orderedAscending }.reversed()
                for version in ordered {
                    if candidates.count >= 12 { break }
                    if let fields = await releaseFields(path: "dists/\(suite)/\(version)/Release", baseURL: baseURL),
                       let info = distInfo(fields: fields, path: "dists/\(suite)/\(version)") {
                        candidates.append(info)
                    }
                }
                if candidates.count >= 12 { break }
            }
        }

        for info in candidates {
            var found: [DebPackage] = []
            for component in info.components {
                for arch in info.architectures {
                    for name in ["Packages.gz", "Packages.xz", "Packages.bz2", "Packages"] {
                        let path = "\(info.path)/\(component)/binary-\(arch)/\(name)"
                        guard let url = URL(string: path, relativeTo: baseURL) else { continue }
                        guard let data = try? await fetch(url),
                              let text = decompressText(data, name: name),
                              text.contains("Package:") else { continue }
                        let packages = parsePackages(text, sourceID: sourceID, base: normalized)
                        if !packages.isEmpty { found.append(contentsOf: packages) }
                        break
                    }
                }
            }
            if !found.isEmpty {
                return (found, info.label)
            }
        }
        throw FetchError.noIndex
    }

    struct DistInfo {
        var path: String
        var components: [String]
        var architectures: [String]
        var label: String?
    }

    nonisolated static func distInfo(fields: [String: String], path: String) -> DistInfo? {
        var components = ["main"]
        var architectures = ["iphoneos-arm64", "iphoneos-arm", "iphoneos-arm64e"]
        if let value = fields["architectures"] {
            let list = value.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            if !list.isEmpty {
                let preferred = list.filter { $0.lowercased().contains("iphoneos") }
                if preferred.isEmpty { return nil }
                architectures = preferred
            }
        }
        if let value = fields["components"] {
            let list = value.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            if !list.isEmpty { components = list }
        }
        let rawLabel = fields["label"] ?? fields["origin"]
        let label = (rawLabel?.isEmpty == false) ? rawLabel : nil
        return DistInfo(path: path, components: components, architectures: architectures, label: label)
    }

    nonisolated static func releaseFields(path: String, baseURL: URL) async -> [String: String]? {
        guard let url = URL(string: path, relativeTo: baseURL),
              let data = try? await fetch(url),
              let text = String(data: data, encoding: .utf8) else { return nil }
        let fields = parseFields(text)
        return fields.isEmpty ? nil : fields
    }

    nonisolated static func discoverDirectories(path: String, baseURL: URL) async -> [String] {
        guard let url = URL(string: path, relativeTo: baseURL),
              let data = try? await fetch(url),
              let html = String(data: data, encoding: .utf8) else { return [] }
        let pattern = "href=\"([^\"]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let nsString = html as NSString
        var names: [String] = []
        for match in regex.matches(in: html, range: NSRange(location: 0, length: nsString.length)) {
            guard match.numberOfRanges > 1 else { continue }
            let raw = nsString.substring(with: match.range(at: 1))
            let value = raw.removingPercentEncoding ?? raw
            if value.hasPrefix("?") || value.hasPrefix("/") || value.hasPrefix(".") { continue }
            guard value.hasSuffix("/") else { continue }
            let name = String(value.dropLast())
            if !name.isEmpty && !names.contains(name) {
                names.append(name)
            }
        }
        return names
    }

    nonisolated static func fetchLabel(baseURL: URL) async -> String? {
        for path in ["Release", "dists/stable/Release"] {
            guard let url = URL(string: path, relativeTo: baseURL),
                  let data = try? await fetch(url),
                  let text = String(data: data, encoding: .utf8) else { continue }
            let fields = parseFields(text)
            if let value = fields["label"] ?? fields["origin"], !value.isEmpty {
                return value
            }
        }
        return nil
    }

    // MARK: - Decompression

    nonisolated static func decompressText(_ data: Data, name: String) -> String? {
        guard let raw = try? Decompressor.decompress(data, name: name) else { return nil }
        return String(data: raw, encoding: .utf8) ?? String(data: raw, encoding: .isoLatin1)
    }

    // MARK: - Parsing

    nonisolated static func parseFields(_ text: String) -> [String: String] {
        parseDeb822(text).first ?? [:]
    }

    nonisolated static func parseDeb822(_ text: String) -> [[String: String]] {
        var entries: [[String: String]] = []
        var current: [String: String] = [:]
        var lastKey: String?

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(rawLine)
            if line.hasSuffix("\r") { line.removeLast() }
            if line.isEmpty {
                if !current.isEmpty {
                    entries.append(current)
                    current = [:]
                }
                lastKey = nil
                continue
            }
            if line.hasPrefix(" ") || line.hasPrefix("\t") {
                if let key = lastKey {
                    let continuation = String(line.dropFirst())
                    if let existing = current[key] {
                        current[key] = existing + "\n" + continuation
                    } else {
                        current[key] = continuation
                    }
                }
                continue
            }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            current[key] = value
            lastKey = key
        }
        if !current.isEmpty { entries.append(current) }
        return entries
    }

    nonisolated static func parsePackages(_ text: String, sourceID: UUID, base: String) -> [DebPackage] {
        let entries = parseDeb822(text)
        var result: [DebPackage] = []
        result.reserveCapacity(entries.count)
        for fields in entries {
            guard let pkg = fields["package"], let version = fields["version"] else { continue }
            let filename = fields["filename"] ?? ""
            guard !filename.isEmpty else { continue }
            let arch = fields["architecture"] ?? ""
            if !arch.isEmpty && !isCompatibleArch(arch) { continue }
            let rawDescription = (fields["description"] ?? "").replacingOccurrences(of: "\n.", with: "\n\n")
            let summary = rawDescription.components(separatedBy: "\n").first?.trimmingCharacters(in: .whitespaces) ?? ""
            let item = DebPackage(
                package: pkg,
                name: (fields["name"] ?? pkg).trimmingCharacters(in: .whitespaces),
                version: version,
                architecture: arch,
                section: fields["section"] ?? "",
                author: fields["author"] ?? "",
                maintainer: fields["maintainer"] ?? "",
                summary: summary,
                descriptionText: rawDescription.trimmingCharacters(in: .whitespacesAndNewlines),
                depends: fields["depends"] ?? "",
                filename: filename,
                size: Int(fields["size"] ?? "") ?? 0,
                installedSize: Int(fields["installed-size"] ?? "") ?? 0,
                sha256: fields["sha256"] ?? "",
                icon: fields["icon"] ?? "",
                depiction: fields["depiction"] ?? fields["sileodepiction"] ?? "",
                sourceID: sourceID,
                sourceBase: base
            )
            result.append(item)
        }
        return result
    }

    nonisolated static func isCompatibleArch(_ arch: String) -> Bool {
        let lower = arch.lowercased()
        if lower == "all" { return true }
        if lower.contains("iphoneos") || lower.contains("arm") { return true }
        if lower.contains("darwin") { return true }
        return false
    }

    nonisolated static func dedupe(_ packages: [DebPackage]) -> [DebPackage] {
        var best: [String: DebPackage] = [:]
        for item in packages {
            if let current = best[item.package] {
                let comparison = compareVersion(item.version, current.version)
                if comparison == .orderedDescending ||
                    (comparison == .orderedSame && archPriority(item.architecture) > archPriority(current.architecture)) {
                    best[item.package] = item
                }
            } else {
                best[item.package] = item
            }
        }
        return best.values.sorted {
            let left = $0.name.lowercased()
            let right = $1.name.lowercased()
            if left == right { return $0.package < $1.package }
            return left < right
        }
    }

    /// 每个包只保留最新版本（并优先 arm64），用于列表展示与搜索。
    nonisolated static func latest(_ packages: [DebPackage]) -> [DebPackage] {
        dedupe(packages)
    }

    /// 同一个包的全部历史版本，按版本从新到旧排序。
    nonisolated static func versions(of package: DebPackage, in packages: [DebPackage]) -> [DebPackage] {
        packages
            .filter { $0.package == package.package && $0.sourceID == package.sourceID }
            .sorted { lhs, rhs in
                let comparison = compareVersion(lhs.version, rhs.version)
                if comparison != .orderedSame {
                    return comparison == .orderedDescending
                }
                return archPriority(lhs.architecture) > archPriority(rhs.architecture)
            }
    }

    nonisolated static func archPriority(_ arch: String) -> Int {
        switch arch.lowercased() {
        case "iphoneos-arm64": return 4
        case "iphoneos-arm64e": return 3
        case "iphoneos-arm": return 2
        case "all": return 1
        default: return 0
        }
    }

    nonisolated static func compareVersion(_ a: String, _ b: String) -> ComparisonResult {
        let left = versionTokens(a)
        let right = versionTokens(b)
        let count = min(left.count, right.count)
        for index in 0..<count {
            let x = left[index]
            let y = right[index]
            if let xi = Int(x), let yi = Int(y) {
                if xi != yi { return xi < yi ? .orderedAscending : .orderedDescending }
            } else if x != y {
                return x < y ? .orderedAscending : .orderedDescending
            }
        }
        if left.count == right.count { return .orderedSame }
        return left.count < right.count ? .orderedAscending : .orderedDescending
    }

    nonisolated static func versionTokens(_ version: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var lastWasDigit: Bool?
        for character in version {
            let isDigit = character.isNumber
            if let last = lastWasDigit, last != isDigit, !current.isEmpty {
                tokens.append(current)
                current = ""
            }
            current.append(character)
            lastWasDigit = isDigit
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }
}
