//
//  PVRClientProtocol+Recordings.swift
//  PVR Client
//
//  Shorthand over the client's recording lists
//

import Foundation

extension PVRClientProtocol {
    /// Completed, in progress and scheduled.
    func everyRecording() async throws -> [Recording] {
        let (completed, recording, scheduled) = try await getAllRecordings()
        return completed + recording + scheduled
    }
}
