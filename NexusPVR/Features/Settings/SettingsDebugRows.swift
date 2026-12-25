//
//  SettingsDebugRows.swift
//  PVR Client
//
//  Plays a test stream in place of the channels (debug builds)
//

import SwiftUI

#if DEBUG
struct SettingsDebugRows: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage("debugStreamEnabled") private var isEnabled = false
    @AppStorage("debugStreamURL") private var url = "http://localhost:9000/video"
    @AppStorage("debugStreamAsRecording") private var isRecording = false

    var body: some View {
        SettingsToggle(title: "Test Stream Override", isOn: $isEnabled)
        if isEnabled {
            #if os(tvOS)
            TextField("Stream URL", text: $url)
                .autocorrectionDisabled()
            #else
            SettingsRow(title: "Stream URL") {
                TextField("Stream URL", text: $url)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(maxWidth: 320)
                    .midnightField()
            }
            #endif
            SettingsToggle(title: "Play as Recording", isOn: $isRecording)
            Button(isRecording ? "Play Test Recording" : "Play Test Stream", action: play)
                .buttonStyle(AccentButtonStyle())
                .padding(.vertical, 9)
        }
    }

    private func play() {
        guard let url = URL(string: url) else { return }
        appState.playStream(
            url: url, title: isRecording ? "Test Recording" : "Test Stream", recordingId: isRecording ? -1 : nil
        )
    }
}
#endif
