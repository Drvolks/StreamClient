//
//  DetailDownloadButton.swift
//  PVR Client
//
//  Keeps a copy of a program or recording on this device, from its details
//

import SwiftUI

#if !os(tvOS)
struct DetailDownloadButton: View {
    @EnvironmentObject private var downloads: DownloadManager
    let source: DownloadSource
    var isProminent = false
    var closesDetails = false
    let download: (DownloadManager) async throws -> Void

    var body: some View {
        let isDownloaded = downloads.hasDownload(for: source)
        DetailActionButton(
            isDownloaded ? "In Downloads" : "Download",
            systemImage: isDownloaded ? "checkmark.circle.fill" : "arrow.down.circle",
            isProminent: isProminent, closesDetails: closesDetails
        ) {
            try await download(downloads)
        }
        .disabled(isDownloaded)
    }
}
#endif
