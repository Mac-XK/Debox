//
//  PackagesView.swift
//  Debox
//

import SwiftUI

struct PackagesView: View {
    @EnvironmentObject private var store: RepoStore
    let source: RepoSource
    @Binding var path: NavigationPath
    @State private var searchText = ""
    @State private var didSeedPush = false

    private var allPackages: [DebPackage] {
        store.latestBySource[source.id] ?? []
    }

    private var filtered: [DebPackage] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return allPackages }
        return allPackages.filter {
            $0.name.lowercased().contains(query) ||
            $0.package.lowercased().contains(query) ||
            $0.summary.lowercased().contains(query) ||
            $0.author.lowercased().contains(query) ||
            $0.section.lowercased().contains(query)
        }
    }

    private var isLoading: Bool {
        store.loadingSources.contains(source.id)
    }

    var body: some View {
        List {
            if let error = store.sourceErrors[source.id] {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            ForEach(filtered) { pkg in
                NavigationLink(value: pkg) {
                    PackageRow(pkg: pkg)
                }
            }
        }
        .listStyle(.plain)
        .searchable(text: $searchText, prompt: "搜索插件")
        .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if isLoading {
                    ProgressView()
                } else {
                    Button {
                        Task { await store.refresh(source.id) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
        .overlay {
            if isLoading && allPackages.isEmpty {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("正在读取索引…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else if allPackages.isEmpty && !isLoading {
                VStack(spacing: 10) {
                    Image(systemName: "tray")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("这个源没有可显示的插件")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else if filtered.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("没有匹配的插件")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task(id: source.id) {
            await store.loadPackages(for: source)
            #if DEBUG
            let list = store.latestBySource[source.id] ?? []
            let seedName = ProcessInfo.processInfo.environment["DEBOX_SEED_PACKAGE_NAME"] ?? ""
            let target = list.first(where: { $0.package == seedName || $0.name == seedName }) ?? list.first
            if ProcessInfo.processInfo.environment["DEBOX_SEED_PACKAGE"] == "1",
               !didSeedPush,
               path.count == 1,
               let first = target {
                didSeedPush = true
                path.append(first)
            }
            #endif
        }
    }
}

struct PackageRow: View {
    @EnvironmentObject private var store: RepoStore
    let pkg: DebPackage

    var body: some View {
        HStack(spacing: 12) {
            PackageIcon(url: pkg.iconURL)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(pkg.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if store.isDownloaded(pkg) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                if !pkg.summary.isEmpty {
                    Text(pkg.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 5) {
                    Text("\(pkg.version) · \(pkg.displaySection)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    ChannelBadge(channel: pkg.channel)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct PackageIcon: View {
    let url: URL?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            Color.secondary.opacity(0.12)
            Image(systemName: "shippingbox.fill")
                .font(.system(size: size * 0.42))
                .foregroundStyle(.secondary)
        }
    }
}
