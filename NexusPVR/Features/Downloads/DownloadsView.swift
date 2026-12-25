//
//  DownloadsView.swift
//  PVR Client
//
//  Programs and recordings kept on this device to watch offline
//

import SwiftUI

#if !os(tvOS)
struct DownloadsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            PageHeader(kicker: "Offline", title: "Downloads", readout: readout)
            #endif
            if downloads.items.isEmpty {
                PageMessage(
                    systemImage: "arrow.down.circle",
                    tint: MidnightPalette.accent,
                    title: "No downloads",
                    detail: "Download a catch-up program or a recording to keep it on this \(Self.device) and watch it offline."
                )
            } else {
                list
            }
        }
        .background(MidnightGradients.ground(colorScheme))
        #if os(iOS)
        .midnightNavigationTitle("Downloads", kicker: "Offline · \(downloads.items.count.counted("download"))")
        #else
        .navigationTitle("Downloads")
        #endif
        .accessibilityIdentifier("downloads-view")
        .task { await downloads.refresh() }
        .errorAlert($downloads.startError, title: "Download")
    }

    private var list: some View {
        MidnightList(refresh: downloads.refresh) {
            section("In progress", downloads.items.filter(\.state.isActive))
            section("Ready to watch", downloads.items.filter { $0.state == .completed })
            section("Failed", downloads.items.filter { $0.state != .completed && !$0.state.isActive })
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [DownloadItem]) -> some View {
        if !items.isEmpty {
            MidnightListSection(title: title, meta: items.count.counted("download")) {
                ForEach(items) { item in
                    DownloadRow(
                        item: item,
                        onPlay: { play(item, fromStart: false) },
                        onPlayFromStart: { play(item, fromStart: true) }
                    )
                }
            }
        }
    }

    #if os(macOS)
    private static let device = "Mac"

    private var readout: String? {
        let active = downloads.items.filter(\.state.isActive).count
        let bytes = downloads.items.filter { $0.state == .completed }.reduce(Int64(0)) { $0 + ($1.byteSize ?? 0) }
        return [
            downloads.items.count.counted("download"),
            bytes.fileSizeText,
            active > 0 ? "\(active) in progress" : nil
        ].dotted
    }
    #else
    private static let device = "device"
    #endif

    private func play(_ item: DownloadItem, fromStart: Bool) {
        guard let url = downloads.fileURL(for: item) else { return }
        if fromStart {
            Task { await downloads.clearPlaybackPosition(for: item) }
        }
        appState.playStream(
            url: url,
            title: item.displayTitle,
            downloadId: item.id,
            resumePosition: fromStart ? nil : item.resumeSeconds,
            fromBeginning: fromStart
        )
    }
}
#endif
