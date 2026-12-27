//
//  PackageDetailView.swift
//  Debox
//

import SwiftUI

struct PackageDetailView: View {
    @EnvironmentObject private var store: RepoStore
    let pkg: DebPackage
    @State private var selectedVersionID: String?
    @State private var message: String?

    private var versions: [DebPackage] {
        let all = store.packagesBySource[pkg.sourceID] ?? [pkg]
        let list = RepoClient.versions(of: pkg, in: all)
        return list.isEmpty ? [pkg] : list
    }

    private var current: DebPackage {
        if let selectedVersionID, let match = versions.first(where: { $0.id == selectedVersionID }) {
            return match
        }
        return versions.first ?? pkg
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .center, spacing: 14) {
                    PackageIcon(url: current.iconURL, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(current.name)
                            .font(.title3.weight(.semibold))
                        Text(current.package)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            Text(current.version)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            ChannelBadge(channel: current.channel)
                        }
                    }
                }
                if !current.summary.isEmpty {
                    Text(current.summary)
                        .font(.subheadline)
                }
            }

            if versions.count > 1 {
                Section("历史版本（\(versions.count)）") {
                    ForEach(versions) { version in
                        Button {
                            selectedVersionID = version.id
                            message = nil
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: version.id == current.id ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(version.id == current.id ? Color.accentColor : Color.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(version.version)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(version.architecture.isEmpty ? "未知架构" : version.architecture)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 6)
                                if version.size > 0 {
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(version.size), countStyle: .file))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                ChannelBadge(channel: version.channel)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section("信息") {
                infoRow("分类", current.displaySection)
                if !current.author.isEmpty { infoRow("作者", current.author) }
                if !current.maintainer.isEmpty { infoRow("维护者", current.maintainer) }
                if !current.architecture.isEmpty { infoRow("架构", current.architecture) }
                if current.size > 0 {
                    infoRow("大小", ByteCountFormatter.string(fromByteCount: Int64(current.size), countStyle: .file))
                }
                if !current.depends.isEmpty { infoRow("依赖", current.depends) }
            }

            if !current.descriptionText.isEmpty {
                Section("描述") {
                    Text(current.descriptionText)
                        .font(.footnote)
                        .textSelection(.enabled)
                }
            }

            Section {
                if store.downloading.contains(current.id) {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("下载中…")
                            .foregroundStyle(.secondary)
                    }
                } else if let fileURL = store.downloadedFileURL(for: current) {
                    ShareLink(item: fileURL) {
                        Label("分享 .deb", systemImage: "square.and.arrow.up")
                    }
                    Button(role: .destructive) {
                        store.deleteDownloaded(at: fileURL)
                    } label: {
                        Label("删除缓存文件", systemImage: "trash")
                    }
                } else {
                    Button {
                        Task { await startDownload() }
                    } label: {
                        Label("下载到 Documents", systemImage: "arrow.down.circle")
                    }
                }
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("操作")
            } footer: {
                Text("文件保存在 Documents/Debox/Downloads，可在“文件”App 中查看")
            }
        }
        .navigationTitle(pkg.name)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: selectedVersionID) { _ in
            message = nil
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.footnote)
    }

    private func startDownload() async {
        message = nil
        if await store.download(current) != nil {
            message = "已下载到 Documents"
        } else {
            message = store.downloadError ?? "下载失败"
        }
    }
}
