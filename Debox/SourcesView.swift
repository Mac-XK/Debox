//
//  SourcesView.swift
//  Debox
//

import SwiftUI
import UIKit

struct SourcesView: View {
    @EnvironmentObject private var store: RepoStore
    @Environment(\.openURL) private var openURL
    @State private var showAddAlert = false
    @State private var newSourceURL = ""
    @State private var path = NavigationPath()

    private var totalPackages: Int {
        store.sources.reduce(0) { $0 + ($1.packageCount ?? 0) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                background

                VStack(spacing: 0) {
                    header

                    if store.sources.isEmpty {
                        emptyState
                    } else {
                        sourceList
                    }
                }

                if let toast = store.toast {
                    Text(toast)
                        .font(.footnote)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 12)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .transition(.opacity)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: RepoSource.self) { source in
                PackagesView(source: source, path: $path)
            }
            .navigationDestination(for: DebPackage.self) { pkg in
                PackageDetailView(pkg: pkg)
            }
            .alert("添加源", isPresented: $showAddAlert) {
                TextField("https://repo.example.com", text: $newSourceURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Button("取消", role: .cancel) { }
                Button("添加") {
                    let value = newSourceURL
                    Task { await store.addSource(value) }
                }
            } message: {
                Text("输入 Cydia / Sileo 源地址")
            }
            .task {
                #if DEBUG
                if ProcessInfo.processInfo.environment["DEBOX_SEED_PUSH"] == "1",
                   path.isEmpty,
                   let first = store.sources.first {
                    path.append(first)
                }
                #endif
            }
            .onChange(of: store.sources) { newValue in
                #if DEBUG
                if ProcessInfo.processInfo.environment["DEBOX_SEED_PUSH"] == "1",
                   path.isEmpty,
                   let first = newValue.first {
                    path.append(first)
                }
                #endif
            }
        }
    }

    // MARK: - Background & header

    private var background: some View {
        LinearGradient(
            colors: [Color.accentColor.opacity(0.16), Color(.systemGroupedBackground)],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Debox")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                Text(headerSubtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Menu {
                Button {
                    Task { await store.refreshAll() }
                } label: {
                    Label("刷新全部源", systemImage: "arrow.triangle.2.circlepath")
                }
                Button {
                    importFromClipboard()
                } label: {
                    Label("从剪贴板导入", systemImage: "doc.on.clipboard")
                }
                Button {
                    exportToClipboard()
                } label: {
                    Label("导出源列表", systemImage: "square.and.arrow.up.on.square")
                }
                Divider()
                Button {
                    openTGChannel()
                } label: {
                    Label("TG 频道", systemImage: "paperplane")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Circle())
                    .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 3)
            }
            .accessibilityLabel("更多操作")

            Button {
                openAddDialog()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.72)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: Circle()
                    )
                    .shadow(color: Color.accentColor.opacity(0.35), radius: 8, x: 0, y: 4)
            }
            .accessibilityLabel("添加源")
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var headerSubtitle: String {
        if store.sources.isEmpty { return "导入 Cydia / Sileo 源，管理你的插件" }
        return "\(store.sources.count) 个源 · \(totalPackages) 个插件"
    }

    // MARK: - Source list

    private var sourceList: some View {
        List {
            ForEach(store.sources) { source in
                Button {
                    path.append(source)
                } label: {
                    SourceCard(source: source)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        store.removeSource(source)
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                }
            }

            Button {
                openTGChannel()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("TG 频道")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("t.me/gyddpu")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                )
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.25), Color.accentColor.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 96, height: 96)
                Image(systemName: "shippingbox")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            VStack(spacing: 6) {
                Text("还没有添加源")
                    .font(.headline)
                Text("支持 Cydia / Sileo 源地址\n例如 https://ellekit.space")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button {
                openAddDialog()
            } label: {
                Label("添加源", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button {
                openTGChannel()
            } label: {
                Label("TG 频道：t.me/gyddpu", systemImage: "paperplane")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 60)
    }

    // MARK: - Actions

    private func openTGChannel() {
        if let url = URL(string: "https://t.me/gyddpu") {
            openURL(url)
        }
    }

    private func openAddDialog() {
        if let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
           !text.isEmpty,
           !text.contains("\n"),
           text.count < 300,
           RepoClient.normalizedBase(text) != nil {
            newSourceURL = text
        } else {
            newSourceURL = ""
        }
        showAddAlert = true
    }

    private func importFromClipboard() {
        guard let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            store.showToast("剪贴板为空")
            return
        }
        Task {
            let count = await store.importSources(from: text)
            store.showToast(count > 0 ? "已导入 \(count) 个源" : "没有新的源")
        }
    }

    private func exportToClipboard() {
        let text = store.exportSourceList()
        guard !text.isEmpty else {
            store.showToast("还没有源")
            return
        }
        UIPasteboard.general.string = text
        store.showToast("已复制 \(store.sources.count) 个源")
    }
}

struct SourceCard: View {
    @EnvironmentObject private var store: RepoStore
    let source: RepoSource

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            SourceIconView(source: source)

            VStack(alignment: .leading, spacing: 5) {
                Text(source.name)
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Image(systemName: "link")
                        .font(.system(size: 9, weight: .semibold))
                    Text(displayHost)
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                statusLine
            }

            Spacer(minLength: 4)

            if store.loadingSources.contains(source.id) {
                ProgressView()
            } else if store.sourceErrors[source.id] != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var displayHost: String {
        if let host = URL(string: source.urlString)?.host { return host }
        return source.urlString
    }

    @ViewBuilder
    private var statusLine: some View {
        if let error = store.sourceErrors[source.id] {
            Text(error)
                .font(.caption2)
                .foregroundStyle(.red)
                .lineLimit(2)
        } else {
            HStack(spacing: 6) {
                if let count = source.packageCount {
                    pill("\(count) 个插件", icon: "square.stack.3d.up.fill")
                }
                if let date = source.lastRefreshed {
                    pill(relativeTime(date), icon: "clock")
                }
                if source.packageCount == nil {
                    pill("未加载", icon: "circle.dashed")
                }
            }
        }
    }

    private func pill(_ text: String, icon: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .semibold))
            Text(text)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
    }

    private func relativeTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct SourceIconView: View {
    let source: RepoSource

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: SourcePalette.colors(for: source.urlString),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let iconURL = source.iconURL.flatMap(URL.init(string:)) {
                AsyncImage(url: iconURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: 48, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var fallback: some View {
        Image(systemName: "shippingbox.fill")
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(.white)
    }
}

enum SourcePalette {
    static let palettes: [[Color]] = [
        [Color(red: 0.42, green: 0.62, blue: 1.00), Color(red: 0.24, green: 0.40, blue: 0.96)],
        [Color(red: 0.98, green: 0.52, blue: 0.36), Color(red: 0.94, green: 0.30, blue: 0.38)],
        [Color(red: 0.40, green: 0.80, blue: 0.62), Color(red: 0.16, green: 0.62, blue: 0.48)],
        [Color(red: 0.72, green: 0.50, blue: 0.98), Color(red: 0.50, green: 0.28, blue: 0.86)],
        [Color(red: 0.99, green: 0.72, blue: 0.30), Color(red: 0.96, green: 0.52, blue: 0.20)],
        [Color(red: 0.35, green: 0.78, blue: 0.92), Color(red: 0.20, green: 0.54, blue: 0.84)]
    ]

    static func colors(for text: String) -> [Color] {
        var hash: UInt64 = 5381
        for byte in text.utf8 {
            hash = ((hash &<< 5) &+ hash) &+ UInt64(byte)
        }
        return palettes[Int(hash % UInt64(palettes.count))]
    }
}
