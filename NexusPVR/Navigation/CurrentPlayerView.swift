//
//  CurrentPlayerView.swift
//  nextpvr-apple-client
//
//  The player for what `AppState` says is playing
//

import SwiftUI

struct CurrentPlayerView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        if let playing = appState.nowPlaying {
            PlayerView(playing: playing).id(playing.id)
        }
    }
}
