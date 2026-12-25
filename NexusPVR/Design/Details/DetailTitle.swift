//
//  DetailTitle.swift
//  PVR Client
//
//  The name of a program or recording over its details, and its badges
//

import SwiftUI

struct DetailTitle: View {
    let title: String
    let isLive: Bool
    let isNew: Bool
    /// Whether it is being recorded, rather than going to be. Nil for neither.
    var isRecording: Bool?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title)
                #if os(tvOS)
                // `.title2` (~45pt) broke a long name over three lines and
                // pushed the synopsis below the fold.
                .font(.tvScaled(size: 34))
                #else
                .font(.title2)
                #endif
                .fontWeight(.bold)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("program-detail-name")
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if isLive { StatusBadge.live() }
                if isNew { StatusBadge.new() }
                if let isRecording { StatusBadge.recording(isActive: isRecording) }
            }
        }
    }
}
