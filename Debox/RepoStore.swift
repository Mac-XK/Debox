//
//  RepoStore.swift
//  Debox
//

import Foundation
import Combine

@MainActor
final class RepoStore: ObservableObject {
    @Published var sources: [RepoSource] = []
    @Published var packagesBySource: [UUID: [DebPackage]] = [:]
    @Published var latestBySource: [UUID: [DebPackage]] = [:]
    @Published var loadingSources: Set<UUID> = []
    @Published var sourceErrors: [UUID: String] = [:]
    @Published var downloads: [DownloadedItem] = []
    @Published var downloading: Set<String> = []
    @Published var downloadError: String?
    @Published var toast: String?

    private let fileManager = FileManager.default
    let downloadsDirectory: URL
    let indexDirectory: URL
    private let sourcesFile: URL

    init() {
        let manager = FileManager.default
        let caches = manager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let documents = manager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let support = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

        let cacheRoot = caches.appendingPathComponent("Debox", isDirectory: true)
        indexDirectory = cacheRoot.appendingPathComponent("Index", isDirectory: true)
        try? manager.createDirectory(at: indexDirectory, withIntermediateDirectories: true)

        let documentsRoot = documents.appendingPathComponent("Debox", isDirectory: true)
        downloadsDirectory = documentsRoot.appendingPathComponent("Downloads", isDirectory: true)
        try? manager.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)

        // Move downloads from the old Caches location into Documents.
        let legacyDownloads = cacheRoot.appendingPathComponent("Downloads", isDirectory: true)
        if let legacyFiles = try? manager.contentsOfDirectory(at: legacyDownloads, includingPropertiesForKeys: nil) {
            for file in legacyFiles {
                let destination = downloadsDirectory.appendingPathComponent(file.lastPathComponent)
                if manager.fileExists(atPath: destination.path) {
                    try? manager.removeItem(at: file)
                } else {
                    try? manager.moveItem(at: file, to: destination)
                }
            }
            try? manager.removeItem(at: legacyDownloads)
        }

        let supportDirectory = support.appendingPathComponent("Debox", isDirectory: true)
        try? manager.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
        sourcesFile = supportDirectory.appendingPathComponent("sources.json")

        loadSources()
        loadDownloads()
        #if DEBUG
        handleDebugSeeds()
        #endif
    }

    // MARK: - Sources

    @discardableResult
    func addSource(_ input: String) async -> RepoSource? {
        guard let normalized = RepoClient.normalizedBase(input) else {
            showToast("请输入有效的源地址")
            return nil
        }
        if sources.contains(where: { $0.urlString.caseInsensitiveCompare(normalized) == .orderedSame }) {
            showToast("这个源已经添加过了")
            return nil
        }
        let source = RepoSource(urlString: normalized, name: defaultName(for: normalized))
        sources.append(source)
        saveSources()
        await refresh(source.id)
        return sources.first(where: { $0.id == source.id })
    }

    func removeSource(_ source: RepoSource) {
        sources.removeAll { $0.id == source.id }
        packagesBySource[source.id] = nil
        latestBySource[source.id] = nil
        sourceErrors[source.id] = nil
        loadingSources.remove(source.id)
        try? fileManager.removeItem(at: cacheURL(for: source.id))
        saveSources()
    }

    func refresh(_ sourceID: UUID) async {
        guard let source = sources.first(where: { $0.id == sourceID }) else { return }
        guard !loadingSources.contains(sourceID) else { return }
        loadingSources.insert(sourceID)
        sourceErrors[sourceID] = nil
        defer { loadingSources.remove(sourceID) }

        do {
            let result = try await RepoClient.fetchIndex(base: source.urlString, sourceID: sourceID)
            let latest = RepoClient.latest(result.packages)
            packagesBySource[sourceID] = result.packages
            latestBySource[sourceID] = latest
            if let index = sources.firstIndex(where: { $0.id == sourceID }) {
                if let label = result.label, !label.isEmpty {
                    sources[index].name = label
                }
                sources[index].lastRefreshed = Date()
                sources[index].packageCount = latest.count
                sources[index].iconURL = source.urlString + "/CydiaIcon.png"
            }
            saveSources()
            await FileUtil.saveCache(result.packages, to: cacheURL(for: sourceID))
        } catch {
            sourceErrors[sourceID] = error.localizedDescription
        }
    }

    func refreshAll() async {
        let ids = sources.map(\.id)
        for id in ids {
            await refresh(id)
        }
    }

    func loadPackages(for source: RepoSource) async {
        if packagesBySource[source.id] != nil { return }
        if let cached = await FileUtil.loadCache(from: cacheURL(for: source.id)) {
            if packagesBySource[source.id] == nil {
                packagesBySource[source.id] = cached
                latestBySource[source.id] = RepoClient.latest(cached)
            }
            if let refreshed = source.lastRefreshed, Date().timeIntervalSince(refreshed) < 24 * 3600 {
                return
            }
        }
        await refresh(source.id)
    }

    /// 供全局搜索使用：确保所有源的索引都已加载（优先缓存，其次网络）。
    func loadAllIfNeeded() async {
        for source in sources where packagesBySource[source.id] == nil {
            await loadPackages(for: source)
        }
    }

    // MARK: - Import / export

    func exportSourceList() -> String {
        sources.map(\.urlString).joined(separator: "\n")
    }

    @discardableResult
    func importSources(from text: String) async -> Int {
        var imported = 0
        let candidates = text.components(separatedBy: CharacterSet.whitespacesAndNewlines)
        for candidate in candidates {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let normalized = RepoClient.normalizedBase(trimmed),
                  !sources.contains(where: { $0.urlString.caseInsensitiveCompare(normalized) == .orderedSame }) else {
                continue
            }
            let source = RepoSource(urlString: normalized, name: defaultName(for: normalized))
            sources.append(source)
            saveSources()
            await refresh(source.id)
            imported += 1
        }
        return imported
    }

    func showToast(_ text: String) {
        toast = text
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard let self else { return }
            if self.toast == text { self.toast = nil }
        }
    }

    private func defaultName(for urlString: String) -> String {
        guard let components = URLComponents(string: urlString), let host = components.host else {
            return urlString
        }
        let path = components.path
        if path.isEmpty || path == "/" { return host }
        return host + path
    }

    private func cacheURL(for id: UUID) -> URL {
        indexDirectory.appendingPathComponent(id.uuidString + ".json")
    }

    private func loadSources() {
        guard let data = try? Data(contentsOf: sourcesFile) else { return }
        if let decoded = try? JSONDecoder().decode([RepoSource].self, from: data) {
            sources = decoded
        }
    }

    private func saveSources() {
        guard let data = try? JSONEncoder().encode(sources) else { return }
        try? data.write(to: sourcesFile, options: .atomic)
    }

    // MARK: - Downloads

    func downloadedFileURL(for package: DebPackage) -> URL? {
        let url = downloadsDirectory.appendingPathComponent(package.fileName)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func isDownloaded(_ package: DebPackage) -> Bool {
        downloadedFileURL(for: package) != nil
    }

    func download(_ package: DebPackage) async -> URL? {
        if let existing = downloadedFileURL(for: package) { return existing }
        guard let remote = package.downloadURL else {
            downloadError = "下载地址无效"
            return nil
        }
        guard !downloading.contains(package.id) else { return nil }
        downloading.insert(package.id)
        downloadError = nil
        defer { downloading.remove(package.id) }

        do {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 60
            configuration.timeoutIntervalForResource = 600
            let session = URLSession(configuration: configuration)
            defer { session.finishTasksAndInvalidate() }

            let (temporaryURL, response) = try await session.download(from: remote)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                throw RepoClient.FetchError.http(code)
            }
            if package.size > 0 {
                let values = try temporaryURL.resourceValues(forKeys: [.fileSizeKey])
                if let size = values.fileSize, size != package.size {
                    throw NSError(domain: "Debox", code: -1, userInfo: [NSLocalizedDescriptionKey: "文件大小校验失败"])
                }
            }
            if !package.sha256.isEmpty {
                let digest = try await Task.detached { try FileUtil.sha256(of: temporaryURL) }.value
                if digest.lowercased() != package.sha256.lowercased() {
                    throw NSError(domain: "Debox", code: -2, userInfo: [NSLocalizedDescriptionKey: "SHA256 校验失败"])
                }
            }

            let destination = downloadsDirectory.appendingPathComponent(package.fileName)
            try? fileManager.removeItem(at: destination)
            try fileManager.moveItem(at: temporaryURL, to: destination)
            loadDownloads()
            return destination
        } catch {
            downloadError = error.localizedDescription
            return nil
        }
    }

    func deleteDownload(_ item: DownloadedItem) {
        try? fileManager.removeItem(at: item.url)
        loadDownloads()
    }

    func deleteDownloaded(at url: URL) {
        try? fileManager.removeItem(at: url)
        loadDownloads()
    }

    func clearDownloads() {
        for item in downloads {
            try? fileManager.removeItem(at: item.url)
        }
        loadDownloads()
    }

    func loadDownloads() {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let urls = (try? fileManager.contentsOfDirectory(
            at: downloadsDirectory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        )) ?? []
        var items: [DownloadedItem] = []
        for url in urls where url.pathExtension.lowercased() == "deb" {
            let values = try? url.resourceValues(forKeys: Set(keys))
            items.append(DownloadedItem(
                url: url,
                name: url.lastPathComponent,
                size: Int64(values?.fileSize ?? 0),
                date: values?.contentModificationDate ?? .distantPast
            ))
        }
        downloads = items.sorted { $0.date > $1.date }
    }

    // MARK: - Debug seeds

    #if DEBUG
    private func handleDebugSeeds() {
        let environment = ProcessInfo.processInfo.environment
        if environment["DEBOX_SEED_REFRESH_ALL"] == "1" {
            Task { await refreshAll() }
        }
        guard let seed = environment["DEBOX_SEED_SOURCE"], !seed.isEmpty else { return }
        let downloadName = environment["DEBOX_SEED_DOWNLOAD"] ?? ""
        Task {
            var source = await addSource(seed)
            if source == nil, let normalized = RepoClient.normalizedBase(seed) {
                source = sources.first(where: { $0.urlString.caseInsensitiveCompare(normalized) == .orderedSame })
                if let existing = source {
                    await loadPackages(for: existing)
                }
            }
            guard let source else { return }
            if !downloadName.isEmpty,
               let package = latestBySource[source.id]?.first(where: { $0.package == downloadName }) {
                _ = await download(package)
            }
        }
    }
    #endif
}
