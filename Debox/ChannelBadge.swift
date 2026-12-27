//
//  ChannelBadge.swift
//  Debox
//

import SwiftUI

struct ChannelBadge: View {
    let channel: PackageChannel

    var body: some View {
        switch channel {
        case .rootless:
            badge("Rootless", color: .green)
        case .rootful:
            badge("Rootful", color: .orange)
        case .universal:
            badge("通用", color: .secondary)
        case .unknown:
            EmptyView()
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(color.opacity(0.12), in: Capsule())
    }
}
