//
//  Models.swift
//  Debox
//

import Foundation

nonisolated struct RepoSource: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var urlString: String
    var name: String
    var addedAt: Date = Date()
    var lastRefreshed: Date?
    var packageCount: Int?
    var iconURL: String?
}

nonisolated enum PackageChannel: String, Sendable {
    case rootless
    case rootful
    case universal
    case unknown
}

nonisolated struct DebPackage: Identifiable, Codable, Hashable, Sendable {
    var package: String
    var name: String
    var version: String
    var architecture: String
    var section: String
    var author: String
    var maintainer: String
    var summary: String
    var descriptionText: String
    var depends: String
    var filename: String
    var size: Int
    var installedSize: Int
    var sha256: String
    var icon: String
    var depiction: String
    var sourceID: UUID
    var sourceBase: String

    var id: String {
        sourceID.uuidString + "|" + package + "|" + architecture + "|" + version
    }

    var displaySection: String {
        section.isEmpty ? "未分类" : section
    }

    var channel: PackageChannel {
        let lower = architecture.lowercased()
        if lower.contains("iphoneos-arm64") { return .rootless }
        if lower.contains("iphoneos-arm") { return .rootful }
        if lower == "all" { return .universal }
        return .unknown
    }

    var channelLabel: String? {
        switch channel {
        case .rootless: return "Rootless"
        case .rootful: return "Rootful"
        case .universal: return "通用"
        case .unknown: return nil
        }
    }

    var iconURL: URL? {
        DebPackage.resolve(icon, base: sourceBase)
    }

    var downloadURL: URL? {
        DebPackage.resolve(filename, base: sourceBase)
    }

    var fileName: String {
        if let downloadURL, !downloadURL.lastPathComponent.isEmpty {
            return downloadURL.lastPathComponent
        }
        return package + ".deb"
    }

    static func resolve(_ raw: String, base: String) -> URL? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.lowercased().hasPrefix("file://") else { return nil }
        var baseString = base
        if !baseString.hasSuffix("/") { baseString += "/" }
        guard let baseURL = URL(string: baseString) else { return nil }
        return URL(string: value, relativeTo: baseURL)?.absoluteURL
    }
}

nonisolated struct DownloadedItem: Identifiable, Hashable, Sendable {
    var url: URL
    var name: String
    var size: Int64
    var date: Date

    var id: String { url.path }
}
