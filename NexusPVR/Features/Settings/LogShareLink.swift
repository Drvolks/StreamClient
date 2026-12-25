//
//  LogShareLink.swift
//  PVR Client
//
//  Share button of the Event Log and playback session pages
//

import SwiftUI

#if !os(tvOS)
struct LogShareLink: View {
    let export: LogExport

    var body: some View {
        ShareLink(item: export, preview: SharePreview(export.title)) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
    }
}
#endif
