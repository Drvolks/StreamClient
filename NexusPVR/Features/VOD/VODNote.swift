//
//  VODNote.swift
//  PVR Client
//
//  A line about a title that could not load, with a button to try again
//

import SwiftUI

#if DISPATCHERPVR
struct VODNote<Message: View>: View {
    let retryTitle: String
    let retry: () async -> Void
    @ViewBuilder let message: Message

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            message.font(VODMetrics.body)
            MidnightButton(title: retryTitle, systemImage: "arrow.clockwise") {
                Task { await retry() }
            }
            .textCase(.uppercase)
        }
        .padding(.top, Theme.spacingMD)
    }
}
#endif
