//
//  RecordingStatus+Style.swift
//  NexusPVR
//
//  Shared status color and icon mappings for recording status
//

import SwiftUI

extension RecordingStatus {
    var statusColor: Color {
        switch self {
        case .pending, .conflict: return Theme.warning
        case .recording: return Theme.recording
        case .ready: return Theme.success
        case .failed, .deleted: return Theme.error
        }
    }
}
