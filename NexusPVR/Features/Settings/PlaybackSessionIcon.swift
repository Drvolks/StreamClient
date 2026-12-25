//
//  PlaybackSessionIcon.swift
//  PVR Client
//
//  Tells a playback session with problems from the others
//

import SwiftUI

struct PlaybackSessionIcon: View {
    let session: PlaybackSession

    var body: some View {
        Image(systemName: session.hasProblems ? "exclamationmark.triangle.fill" : "play.rectangle.fill")
            .foregroundStyle(session.hasProblems ? Theme.error : Theme.accent)
    }
}
