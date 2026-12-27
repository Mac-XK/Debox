//
//  FileUtil.swift
//  Debox
//

import Foundation
import CryptoKit

nonisolated enum FileUtil {
    nonisolated static func saveCache(_ packages: [DebPackage], to url: URL) async {
        guard let data = try? JSONEncoder().encode(packages) else { return }
        try? data.write(to: url, options: .atomic)
    }

    nonisolated static func loadCache(from url: URL) async -> [DebPackage]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([DebPackage].self, from: data)
    }

    nonisolated static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
