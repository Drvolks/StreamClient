//
//  DiscoveredServerRow.swift
//  PVR Client
//
//  A server found on the local network, on the start screen
//

import SwiftUI

struct DiscoveredServerRow: View {
    let server: DiscoveredServer

    var body: some View {
        HStack(spacing: Theme.spacingMD) {
            Image(systemName: "server.rack")
                .foregroundStyle(Theme.accent)
                .font(.title2)
            VStack(alignment: .leading, spacing: 4) {
                Text(server.name)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text(verbatim: server.needsCredentials ? "Requires PIN" : "\(server.host):\(Brand.defaultPort)")
                    .font(.subheadline)
                    .foregroundStyle(server.needsCredentials ? Theme.warning : Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(Theme.spacingLG)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusMD))
    }
}
