//
//  RecordingsListView.swift
//  nextpvr-apple-client
//
//  The Recordings page: the current filter's list, the Series grid, or one
//  series
//

import SwiftUI

struct RecordingsListView: View {
    @EnvironmentObject private var client: PVRClient

    var body: some View {
        RecordingsPage(client: client)
    }
}

#Preview {
    RecordingsListView()
        .environmentObject(PVRClient())
        .environmentObject(AppState())
        .preferredColorScheme(.dark)
}
