//
//  ProgramDetailsModifier.swift
//  PVR Client
//
//  Shows a program's details over a page
//

import SwiftUI

struct ProgramDetailsModifier: ViewModifier {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @Binding var detail: ProgramDetail?
    let onDismiss: (() -> Void)?
    let onRecordingChanged: (() -> Void)?

    func body(content: Content) -> some View {
        content.programDetailPopover(item: $detail, onDismiss: onDismiss) { detail in
            ProgramDetailView(detail, onRecordingChanged: onRecordingChanged)
                .environmentObject(client)
                .environmentObject(appState)
        }
    }
}

extension View {
    func programDetails(
        _ detail: Binding<ProgramDetail?>,
        onDismiss: (() -> Void)? = nil,
        onRecordingChanged: (() -> Void)? = nil
    ) -> some View {
        modifier(ProgramDetailsModifier(detail: detail, onDismiss: onDismiss, onRecordingChanged: onRecordingChanged))
    }
}
