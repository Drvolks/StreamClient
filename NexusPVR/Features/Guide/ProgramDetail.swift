//
//  ProgramDetail.swift
//  nextpvr-apple-client
//
//  The program whose details are shown, and what is already known of its
//  recording
//

import Foundation

struct ProgramDetail: Identifiable {
    let program: Program
    let channel: Channel
    /// Its recording, scheduled or in progress.
    var recordingId: Int?
    /// An earlier airing's recording that can be watched instead.
    var completedRecording: Recording?
    /// The guide time to come back to after playing it from the archive.
    var guideReturnTime: Date?

    var id: String { "\(program.id)-\(channel.id)" }
}
