//
//  ContentView.swift
//  Debox
//

import SwiftUI

struct ContentView: View {
    @StateObject private var store = RepoStore()
    @State private var selection: Int

    init() {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["DEBOX_SEED_TAB"] {
        case "search": _selection = State(initialValue: 1)
        case "downloads": _selection = State(initialValue: 2)
        default: _selection = State(initialValue: 0)
        }
        #else
        _selection = State(initialValue: 0)
        #endif
    }

    var body: some View {
        TabView(selection: $selection) {
            SourcesView()
                .tabItem { Label("源", systemImage: "shippingbox") }
                .tag(0)
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                .tag(1)
            DownloadsView()
                .tabItem { Label("下载", systemImage: "arrow.down.circle") }
                .tag(2)
        }
        .environmentObject(store)
    }
}

#Preview {
    ContentView()
}
