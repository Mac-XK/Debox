//
//  SearchView.swift
//  Debox
//

import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: RepoStore
    @State private var query = ""
    @State private var selectedSection: String?
    @State private var channelFilter: ChannelFilter = .all
    @State private var selectedSourceID: UUID?
    @State private var path = NavigationPath()

    enum ChannelFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case rootless = "Rootless"
        case rootful = "Rootful"

        var id: String { rawValue }
    }

    private var allLatest: [DebPackage] {
        var result: [DebPackage] = []
        for source in store.sources {
            if let selectedSourceID, source.id != selectedSourceID { continue }
            result.append(contentsOf: store.latestBySource[source.id] ?? [])
        }
        return result
    }

    private var sectionCounts: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for item in allLatest {
            counts[item.displaySection, default: 0] += 1
        }
        return counts
            .map { (name: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }
    }

    private var results: [DebPackage] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = allLatest.filter { item in
            if let selectedSection, item.displaySection != selectedSection { return false }
            switch channelFilter {
            case .all:
                break
            case .rootless:
                if item.channel != .rootless { return false }
            case .rootful:
                if item.channel != .rootful { return false }
            }
            if keyword.isEmpty { return true }
            return item.name.lowercased().contains(keyword)
                || item.package.lowercased().contains(keyword)
                || item.summary.lowercased().contains(keyword)
                || item.author.lowercased().contains(keyword)
                || item.section.lowercased().contains(keyword)
        }
        return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var selectedSourceName: String {
        if let selectedSourceID, let source = store.sources.first(where: { $0.id == selectedSourceID }) {
            return source.name
        }
        return "全部源"
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                LinearGradient(
                    colors: [Color.accentColor.opacity(0.16), Color(.systemGroupedBackground)],
                    startPoint: .top,
                    endPoint: .center
                )
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    searchBar
                    filterRow
                    sectionChips
                    resultsList
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: DebPackage.self) { pkg in
                PackageDetailView(pkg: pkg)
            }
            .task {
                await store.loadAllIfNeeded()
            }
            .onChange(of: selectedSourceID) { _ in
                selectedSection = nil
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("搜索全部源的插件", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private var filterRow: some View {
        HStack(spacing: 10) {
            Menu {
                Button {
                    selectedSourceID = nil
                } label: {
                    if selectedSourceID == nil {
                        Label("全部源", systemImage: "checkmark")
                    } else {
                        Text("全部源")
                    }
                }
                ForEach(store.sources) { source in
                    Button {
                        selectedSourceID = source.id
                    } label: {
                        if selectedSourceID == source.id {
                            Label(source.name, systemImage: "checkmark")
                        } else {
                            Text(source.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "shippingbox")
                    Text(selectedSourceName)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
            }

            Picker("架构筛选", selection: $channelFilter) {
                ForEach(ChannelFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private var sectionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("全部", active: selectedSection == nil) {
                    selectedSection = nil
                }
                ForEach(sectionCounts, id: \.name) { item in
                    chip("\(item.name) \(item.count)", active: selectedSection == item.name) {
                        selectedSection = selectedSection == item.name ? nil : item.name
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, 10)
        .padding(.bottom, 2)
    }

    private var resultsList: some View {
        List {
            ForEach(results) { pkg in
                NavigationLink(value: pkg) {
                    SearchRow(
                        pkg: pkg,
                        sourceName: store.sources.first(where: { $0.id == pkg.sourceID })?.name ?? ""
                    )
                }
                .listRowBackground(Color(uiColor: .secondarySystemGroupedBackground))
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .overlay {
            if results.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(query.isEmpty ? "没有可显示的插件" : "没有匹配的插件")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(active ? .semibold : .regular))
                .foregroundStyle(active ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(active ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct SearchRow: View {
    @EnvironmentObject private var store: RepoStore
    let pkg: DebPackage
    let sourceName: String

    var body: some View {
        HStack(spacing: 12) {
            PackageIcon(url: pkg.iconURL)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(pkg.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    ChannelBadge(channel: pkg.channel)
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
                HStack(spacing: 4) {
                    Text(sourceName)
                        .lineLimit(1)
                    Text("·")
                    Text(pkg.version)
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }
}
